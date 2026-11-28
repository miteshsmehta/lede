import AppKit
import PDFKit
import WebKit

/// Renders a document offscreen for export and printing.
///
/// PDF and HTML match what the reader sees: the theme, fonts and light or dark appearance. Printing on
/// paper always uses the light palette on white.
///
/// Uses the same page, theme and scripts as the preview, waits for math, diagrams and fonts, then
/// produces a standalone HTML file, a paginated PDF, or a print job.
@MainActor
public final class DocumentExporter: NSObject, WKNavigationDelegate {
    public enum ExportError: LocalizedError {
        case renderFailed
        case printFailed

        public var errorDescription: String? {
            switch self {
            case .renderFailed: "The document couldn't be rendered for export."
            case .printFailed: "The document couldn't be printed."
            }
        }
    }

    private let html: String
    private let themeCSS: String
    private let title: String
    private let dark: Bool
    private let assets = AssetSchemeHandler()
    private var window: NSWindow?
    private var webView: WKWebView?
    private var loaded: CheckedContinuation<Void, Never>?
    private var printed: CheckedContinuation<Bool, Never>?

    /// - Parameters:
    ///   - html: Rendered document HTML (from `HTMLRenderer`).
    ///   - themeCSS: Theme variables, as given to the preview.
    ///   - documentDirectory: Accessible folder for relative images, if any.
    ///   - title: Document title for the HTML `<title>` and print job.
    ///   - dark: Export PDF and HTML in the theme's dark palette, as the app currently shows it.
    public init(html: String, themeCSS: String, documentDirectory: URL?, title: String, dark: Bool = false) {
        self.html = html
        self.themeCSS = themeCSS
        self.title = title
        self.dark = dark
        assets.documentDirectory = documentDirectory
    }

    // MARK: Outputs

    /// A single self-contained HTML file: styles inline, used fonts and local images embedded, no scripts.
    public func standaloneHTML() async throws -> String {
        let webView = try await prepare()
        let result = try await webView.callAsyncJavaScript(
            "return lede.exportPage(title)",
            arguments: ["title": title],
            contentWorld: .page
        )
        guard let page = result as? [String: Any], let html = page["html"] as? String else {
            throw ExportError.renderFailed
        }
        let families = Set((page["families"] as? [String]) ?? [])
        return StandalonePage.finish(html, keepingFamilies: families, dark: dark, resolve: assets.fileURL(for:))
    }

    /// A paginated PDF at `url`, using the default paper size, with the page colour running to the edges.
    public func writePDF(to url: URL) async throws {
        let webView = try await prepare(appearance: dark ? .darkAqua : .aqua, paper: false)
        let background = try await pageBackground(of: webView)
        let draft = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        defer { try? FileManager.default.removeItem(at: draft) }
        let info = Self.printInfo()
        info.jobDisposition = .save
        info.dictionary().setObject(draft, forKey: NSPrintInfo.AttributeKey.jobSavingURL.rawValue as NSString)
        guard try await runPrint(info: info, showPanels: false, sheetWindow: nil) else {
            throw ExportError.printFailed
        }
        // WebKit paints the page colour only inside the print margins; fill whole pages beneath it.
        try Self.fillPages(of: draft, with: background, writingTo: url)
    }

    /// Shows the print panel as a sheet on `window` and prints, light on white.
    public func print(from window: NSWindow?) async throws {
        _ = try await prepare(appearance: .aqua, paper: true)
        _ = try await runPrint(info: Self.printInfo(), showPanels: true, sheetWindow: window)
    }

    // MARK: Rendering

    private func prepare(appearance: NSAppearance.Name? = nil, paper: Bool = false) async throws -> WKWebView {
        if let webView { return webView }
        let appearanceName = appearance ?? (dark ? .darkAqua : .aqua)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(assets, forURLScheme: AssetSchemeHandler.scheme)
        let frame = NSRect(x: 0, y: 0, width: 820, height: 1100)
        let webView = WKWebView(frame: frame, configuration: configuration)
        webView.appearance = NSAppearance(named: appearanceName)
        webView.navigationDelegate = self

        // Printing a WKWebView needs it to be in a window; keep that window off screen.
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearanceName)
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.contentView = webView
        window.orderBack(nil)
        self.window = window
        self.webView = webView

        await withCheckedContinuation { continuation in
            loaded = continuation
            webView.loadHTMLString(PreviewTemplate.page(themeCSS: themeCSS), baseURL: nil)
        }
        _ = try await webView.callAsyncJavaScript(
            "document.body.classList.toggle('paper', paper); lede.setLayout('readable'); lede.setContent(html); await lede.settle();",
            arguments: ["html": html, "paper": paper],
            contentWorld: .page
        )
        if appearanceName == .darkAqua {
            // WebKit evaluates `prefers-color-scheme` as light when printing, so a dark PDF would get the
            // light palette inside the margins. Make the dark rules unconditional for this page.
            _ = try await webView.callAsyncJavaScript(
                """
                const pin = (rules) => {
                  for (const rule of rules) {
                    if (rule instanceof CSSMediaRule && rule.media.mediaText.includes('prefers-color-scheme: dark')) {
                      rule.media.mediaText = 'all';
                    } else if (rule.cssRules) {
                      pin(rule.cssRules);
                    }
                  }
                };
                for (const sheet of document.styleSheets) pin(sheet.cssRules);
                document.documentElement.style.colorScheme = 'dark';
                """,
                arguments: [:],
                contentWorld: .page
            )
        }
        return webView
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        // The export page never navigates; links stay inert while it renders offscreen.
        PreviewNavigation.decide(url: navigationAction.request.url, userClicked: false) == .allow ? .allow : .cancel
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded?.resume()
        loaded = nil
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        loaded?.resume()
        loaded = nil
    }

    /// Closes the offscreen window. Call when done.
    public func close() {
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
        webView = nil
    }

    // MARK: Printing

    private func pageBackground(of webView: WKWebView) async throws -> NSColor {
        let value = try await webView.callAsyncJavaScript(
            "return getComputedStyle(document.body).backgroundColor",
            contentWorld: .page
        ) as? String
        return value.flatMap(Self.color(css:)) ?? .white
    }

    /// Parses `rgb(r, g, b)` / `rgba(r, g, b, a)` as returned by getComputedStyle.
    nonisolated static func color(css: String) -> NSColor? {
        let numbers = css.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        guard numbers.count >= 3 else { return nil }
        return NSColor(srgbRed: numbers[0] / 255, green: numbers[1] / 255, blue: numbers[2] / 255, alpha: 1)
    }

    nonisolated static func fillPages(of source: URL, with color: NSColor, writingTo destination: URL) throws {
        guard let document = PDFDocument(url: source), document.pageCount > 0 else { throw ExportError.printFailed }
        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw ExportError.printFailed }
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            var box = page.bounds(for: .mediaBox)
            let info = [kCGPDFContextMediaBox as String: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary
            context.beginPDFPage(info)
            context.setFillColor(color.cgColor)
            context.fill(box)
            page.draw(with: .mediaBox, to: context)
            context.endPDFPage()
        }
        context.closePDF()
        if let docTitle = document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String, !docTitle.isEmpty {
            // Keep the title metadata from the print job.
            let finished = PDFDocument(data: output as Data)
            finished?.documentAttributes = [PDFDocumentAttribute.titleAttribute: docTitle]
            if let finished, finished.write(to: destination) { return }
        }
        try (output as Data).write(to: destination, options: .atomic)
    }

    private static func printInfo() -> NSPrintInfo {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.topMargin = 54
        info.bottomMargin = 54
        info.leftMargin = 60
        info.rightMargin = 60
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        return info
    }

    private func runPrint(info: NSPrintInfo, showPanels: Bool, sheetWindow: NSWindow?) async throws -> Bool {
        let webView = try await prepare()
        guard let offscreen = window else { throw ExportError.renderFailed }
        let operation = webView.printOperation(with: info)
        operation.jobTitle = title
        operation.showsPrintPanel = showPanels
        operation.showsProgressPanel = showPanels
        // WKWebView's print view has a zero frame until given one, which prints blank pages.
        operation.view?.frame = webView.bounds
        return await withCheckedContinuation { continuation in
            printed = continuation
            operation.runModal(
                for: sheetWindow ?? offscreen,
                delegate: self,
                didRun: #selector(printOperationDidRun(_:success:contextInfo:)),
                contextInfo: nil
            )
        }
    }

    /// AppKit calls this on a background thread when the operation runs without panels (PDF export),
    /// so hop back to the main actor before touching state.
    @objc nonisolated private func printOperationDidRun(
        _ operation: NSPrintOperation,
        success: Bool,
        contextInfo: UnsafeMutableRawPointer?
    ) {
        Task { @MainActor in
            self.printed?.resume(returning: success)
            self.printed = nil
        }
    }
}

/// Post-processing for exported pages, kept free of WebKit so it can be tested.
enum StandalonePage {
    /// Embeds used fonts and local images as data URIs and drops unused `@font-face` rules. The page is
    /// pinned to the appearance it was rendered in, so text always matches its pre-rendered diagrams.
    static func finish(
        _ html: String,
        keepingFamilies families: Set<String>,
        dark: Bool = false,
        resolve: (URL) -> URL?
    ) -> String {
        var page = dark ? forceDarkMode(in: html) : removeDarkMode(from: html)
        page = rewriteFontFaces(in: page, keeping: families, resolve: resolve)
        page = embedImages(in: page, resolve: resolve)
        return page
    }

    static func removeDarkMode(from css: String) -> String {
        var result = ""
        var rest = Substring(css)
        while let start = rest.range(of: "@media (prefers-color-scheme: dark)") {
            result += rest[..<start.lowerBound]
            guard let open = rest[start.upperBound...].firstIndex(of: "{") else {
                rest = rest[start.lowerBound...]
                break
            }
            var depth = 0
            var index = open
            while index < rest.endIndex {
                if rest[index] == "{" { depth += 1 }
                if rest[index] == "}" { depth -= 1; if depth == 0 { break } }
                index = rest.index(after: index)
            }
            rest = index < rest.endIndex ? rest[rest.index(after: index)...] : ""
        }
        return result + rest
    }

    /// Makes dark-mode rules unconditional, so a dark export stays dark in any reader's browser.
    static func forceDarkMode(in css: String) -> String {
        css.replacingOccurrences(of: "@media (prefers-color-scheme: dark)", with: "@media all")
    }

    static func rewriteFontFaces(in html: String, keeping families: Set<String>, resolve: (URL) -> URL?) -> String {
        let pattern = /@font-face\s*\{[^}]*\}/
        return html.replacing(pattern) { match in
            let rule = String(match.output)
            guard let family = rule.firstMatch(of: /font-family:\s*["']?([^;"']+)["']?/)?.output.1,
                  families.contains(String(family).trimmingCharacters(in: .whitespaces)) else { return "" }
            return embedURLs(in: rule, resolve: resolve)
        }
    }

    static func embedImages(in html: String, resolve: (URL) -> URL?) -> String {
        html.replacing(/src="(lede-asset:\/\/doc\/[^"]+)"/) { match in
            guard let data = dataURI(String(match.output.1), resolve: resolve) else { return String(match.output.0) }
            return "src=\"\(data)\""
        }
    }

    private static func embedURLs(in css: String, resolve: (URL) -> URL?) -> String {
        css.replacing(/url\(["']?(lede-asset:\/\/[^)"']+)["']?\)/) { match in
            guard let data = dataURI(String(match.output.1), resolve: resolve) else { return String(match.output.0) }
            return "url(\"\(data)\")"
        }
    }

    private static func dataURI(_ address: String, resolve: (URL) -> URL?) -> String? {
        guard let url = URL(string: address), let file = resolve(url), let data = try? Data(contentsOf: file) else {
            return nil
        }
        let mime = AssetSchemeHandler.mimeType(forExtension: file.pathExtension)
        return "data:\(mime);base64,\(data.base64EncodedString())"
    }
}
