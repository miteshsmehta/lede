import AppKit
import WebKit

/// Renders a document offscreen, always in light appearance, for export and printing.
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
    public init(html: String, themeCSS: String, documentDirectory: URL?, title: String) {
        self.html = html
        self.themeCSS = themeCSS
        self.title = title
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
        return StandalonePage.finish(html, keepingFamilies: families, resolve: assets.fileURL(for:))
    }

    /// A paginated PDF at `url`, using the default paper size.
    public func writePDF(to url: URL) async throws {
        let info = Self.printInfo()
        info.jobDisposition = .save
        info.dictionary().setObject(url, forKey: NSPrintInfo.AttributeKey.jobSavingURL.rawValue as NSString)
        guard try await runPrint(info: info, showPanels: false, sheetWindow: nil) else {
            throw ExportError.printFailed
        }
    }

    /// Shows the print panel as a sheet on `window` and prints.
    public func print(from window: NSWindow?) async throws {
        _ = try await runPrint(info: Self.printInfo(), showPanels: true, sheetWindow: window)
    }

    // MARK: Rendering

    private func prepare() async throws -> WKWebView {
        if let webView { return webView }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(assets, forURLScheme: AssetSchemeHandler.scheme)
        let frame = NSRect(x: 0, y: 0, width: 820, height: 1100)
        let webView = WKWebView(frame: frame, configuration: configuration)
        webView.appearance = NSAppearance(named: .aqua)
        webView.navigationDelegate = self

        // Printing a WKWebView needs it to be in a window; keep that window off screen.
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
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
            "lede.setLayout('readable'); lede.setContent(html); await lede.settle();",
            arguments: ["html": html],
            contentWorld: .page
        )
        return webView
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
    /// Embeds used fonts and local images as data URIs, drops unused `@font-face` rules and dark-mode
    /// blocks (the export is light, matching its pre-rendered diagrams).
    static func finish(_ html: String, keepingFamilies families: Set<String>, resolve: (URL) -> URL?) -> String {
        var page = removeDarkMode(from: html)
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
