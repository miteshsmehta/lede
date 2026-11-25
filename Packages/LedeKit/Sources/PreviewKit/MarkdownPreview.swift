import AppKit
import MarkdownCore
import SwiftUI
import WebKit

/// Rendered Markdown preview. Loads one page, then swaps content, theme and layout in place via JavaScript.
public struct MarkdownPreview: NSViewRepresentable {
    public var html: String
    public var themeCSS: String
    /// When true the text uses the full window width instead of a readable line length.
    public var fullWidth: Bool
    /// Folder that relative image paths resolve against (must already be accessible).
    public var documentDirectory: URL?
    /// Text zoom, 1 = 100%.
    public var scale: Double
    /// Shared scroll position with the editor and outline.
    public var sync: ScrollSync?

    public init(
        html: String,
        themeCSS: String,
        fullWidth: Bool = false,
        documentDirectory: URL? = nil,
        scale: Double = 1,
        sync: ScrollSync? = nil
    ) {
        self.html = html
        self.themeCSS = themeCSS
        self.fullWidth = fullWidth
        self.documentDirectory = documentDirectory
        self.scale = scale
        self.sync = sync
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
        context.coordinator.setDocumentDirectory(documentDirectory, in: webView)
        context.coordinator.show(State(html: html, css: themeCSS, fullWidth: fullWidth, scale: scale), in: webView)
    }

    struct State: Equatable {
        var html: String
        var css: String
        var fullWidth: Bool
        var scale: Double
    }

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate {
        private var isLoaded = false
        private var pending: State?
        private var shown: State?
        var assets: AssetSchemeHandler?
        private weak var sync: ScrollSync?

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
            if shown?.fullWidth != state.fullWidth {
                webView.evaluateJavaScript("lede.setFullWidth(\(state.fullWidth))")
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
