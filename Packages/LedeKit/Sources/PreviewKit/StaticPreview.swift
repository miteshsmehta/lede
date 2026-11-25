import AppKit
import WebKit

/// A read-only preview web view outside SwiftUI, e.g. for the Quick Look extension.
/// Same page, theme and scripts as the app's preview; links open in the browser.
@MainActor
public final class StaticPreview: NSObject, WKNavigationDelegate {
    public let webView: WKWebView
    private let assets = AssetSchemeHandler()
    private var loaded: CheckedContinuation<Void, Never>?
    private var isLoaded = false

    public init(themeCSS: String, documentDirectory: URL? = nil) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        assets.documentDirectory = documentDirectory
        configuration.setURLSchemeHandler(assets, forURLScheme: AssetSchemeHandler.scheme)
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.loadHTMLString(PreviewTemplate.page(themeCSS: themeCSS), baseURL: nil)
    }

    /// Shows rendered document HTML and waits until math and diagrams have been drawn.
    public func show(html: String, layout: PreviewLayout = .readable) async {
        if !isLoaded {
            await withCheckedContinuation { loaded = $0 }
        }
        _ = try? await webView.callAsyncJavaScript(
            "document.body.classList.add('static'); lede.setLayout(layout); lede.setContent(html); await lede.settle();",
            arguments: ["html": html, "layout": layout.rawValue],
            contentWorld: .page
        )
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        loaded?.resume()
        loaded = nil
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
            if url.scheme == "about" { return url.fragment == nil ? .cancel : .allow }
            NSWorkspace.shared.open(url)
            return .cancel
        }
        return .allow
    }
}
