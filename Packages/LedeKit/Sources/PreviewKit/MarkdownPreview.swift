import AppKit
import MarkdownCore
import SwiftUI
import WebKit

/// One find-in-preview step: search for `query` forwards or backwards. Bump `id` to run it again.
public struct PreviewFindRequest: Equatable, Sendable {
    public var query: String
    public var backwards: Bool
    public var id: Int

    public init(query: String, backwards: Bool = false, id: Int) {
        self.query = query
        self.backwards = backwards
        self.id = id
    }
}

/// Where a find-in-preview step landed: `current` is 1-based, 0 when nothing matched.
public struct PreviewFindResult: Equatable, Sendable {
    public var count: Int
    public var current: Int

    public init(count: Int = 0, current: Int = 0) {
        self.count = count
        self.current = current
    }
}

/// Preview width modes.
public enum PreviewLayout: String, CaseIterable, Identifiable, Sendable {
    /// Text at a comfortable line length; everything stays inside it.
    case readable
    /// Text at a comfortable line length; diagrams, and tables or code too wide for it, break out wider.
    case wide
    /// Everything uses the whole window.
    case full

    public var id: Self { self }

    public var title: String {
        switch self {
        case .readable: "Readable Width"
        case .wide: "Wide Diagrams and Tables"
        case .full: "Full Width"
        }
    }
}

/// Rendered Markdown preview. Loads one page, then swaps content, theme and layout in place via JavaScript.
public struct MarkdownPreview: NSViewRepresentable {
    public var html: String
    public var themeCSS: String
    /// How wide text and wide content (diagrams, tables, code) run.
    public var layout: PreviewLayout
    /// Folder that relative image paths resolve against (must already be accessible).
    public var documentDirectory: URL?
    /// Text zoom, 1 = 100%.
    public var scale: Double
    /// Shared scroll position with the editor and outline.
    public var sync: ScrollSync?
    /// Latest find-in-preview request; a new `id` runs it.
    public var find: PreviewFindRequest?
    /// Receives the match count and current match after each find.
    public var onFind: (@MainActor (PreviewFindResult) -> Void)?

    public init(
        html: String,
        themeCSS: String,
        layout: PreviewLayout = .readable,
        documentDirectory: URL? = nil,
        scale: Double = 1,
        sync: ScrollSync? = nil,
        find: PreviewFindRequest? = nil,
        onFind: (@MainActor (PreviewFindResult) -> Void)? = nil
    ) {
        self.html = html
        self.themeCSS = themeCSS
        self.layout = layout
        self.documentDirectory = documentDirectory
        self.scale = scale
        self.sync = sync
        self.find = find
        self.onFind = onFind
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let assets = AssetSchemeHandler()
        assets.documentDirectory = documentDirectory
        context.coordinator.assets = assets
        configuration.setURLSchemeHandler(assets, forURLScheme: AssetSchemeHandler.scheme)
        configuration.userContentController.add(MessageProxy(context.coordinator), name: "lede")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(PreviewTemplate.page(themeCSS: themeCSS), baseURL: nil)
        return webView
    }

    public func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.attach(sync: sync, to: webView)
        context.coordinator.run(find, in: webView, report: onFind)
        context.coordinator.setDocumentDirectory(documentDirectory, in: webView)
        context.coordinator.show(State(html: html, css: themeCSS, layout: layout, scale: scale), in: webView)
    }

    struct State: Equatable {
        var html: String
        var css: String
        var layout: PreviewLayout
        var scale: Double
    }

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate {
        private var isLoaded = false
        private var pending: State?
        private var shown: State?
        var assets: AssetSchemeHandler?
        private weak var sync: ScrollSync?
        private var lastFindID: Int?

        func run(_ request: PreviewFindRequest?, in webView: WKWebView, report: (@MainActor (PreviewFindResult) -> Void)?) {
            guard let request, request.id != lastFindID, isLoaded else { return }
            lastFindID = request.id
            Task { @MainActor in
                let result = try? await webView.callAsyncJavaScript(
                    "return lede.find(query, backwards)",
                    arguments: ["query": request.query, "backwards": request.backwards],
                    contentWorld: .page
                ) as? [NSNumber]
                report?(PreviewFindResult(count: result?.first?.intValue ?? 0, current: result?.last?.intValue ?? 0))
            }
        }

        func attach(sync: ScrollSync?, to webView: WKWebView) {
            guard self.sync !== sync else { return }
            self.sync = sync
            sync?.scrollPreview = { [weak self, weak webView] line, animated in
                guard let self, let webView, self.isLoaded else { return }
                webView.evaluateJavaScript("lede.scrollToLine(\(line), \(animated))")
            }
        }

        func receive(_ message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], body["type"] as? String == "scroll",
                  let line = (body["line"] as? NSNumber)?.doubleValue else { return }
            let reading = (body["reading"] as? NSNumber)?.doubleValue
            let atEnd = (body["atEnd"] as? NSNumber)?.boolValue ?? false
            sync?.previewDidScroll(to: line, reading: reading, atEnd: atEnd)
        }

        func setDocumentDirectory(_ directory: URL?, in webView: WKWebView) {
            guard let assets, assets.documentDirectory != directory else { return }
            assets.documentDirectory = directory
            if isLoaded { webView.evaluateJavaScript("lede.reloadImages()") }
        }

        func show(_ state: State, in webView: WKWebView) {
            guard isLoaded else {
                pending = state
                return
            }
            if shown?.css != state.css {
                webView.evaluateJavaScript("lede.setTheme(\(Self.jsString(state.css)))")
            }
            if shown?.layout != state.layout {
                webView.evaluateJavaScript("lede.setLayout('\(state.layout.rawValue)')")
            }
            if shown?.scale != state.scale {
                webView.evaluateJavaScript("lede.setScale(\(state.scale))")
            }
            if shown?.html != state.html {
                webView.evaluateJavaScript("lede.setContent(\(Self.jsString(state.html)))")
            }
            shown = state
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            if let pending {
                self.pending = nil
                show(pending, in: webView)
            }
        }

        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            // Links open in the user's browser; in-page anchors (footnotes, about:blank#…) stay here.
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                if url.scheme == "about" {
                    return url.fragment == nil ? .cancel : .allow
                }
                NSWorkspace.shared.open(url)
                return .cancel
            }
            return .allow
        }

        static func jsString(_ value: String) -> String {
            guard let data = try? JSONEncoder().encode(value), let json = String(data: data, encoding: .utf8) else {
                return "\"\""
            }
            return json
        }
    }
}

/// Forwards page messages without the content controller retaining the coordinator.
@MainActor
private final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var coordinator: MarkdownPreview.Coordinator?

    init(_ coordinator: MarkdownPreview.Coordinator) {
        self.coordinator = coordinator
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        coordinator?.receive(message)
    }
}
