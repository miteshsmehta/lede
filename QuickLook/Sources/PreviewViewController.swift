import AppKit
import MarkdownRender
import PreviewKit
import QuickLookUI
import Theming

/// Quick Look (space bar in Finder) preview of Markdown files, rendered like Lede's preview.
///
/// Uses the Paper theme: the extension runs in its own sandbox and can't read the app's theme choice
/// without an App Group, which needs a signing team.
final class PreviewViewController: NSViewController, QLPreviewingController {
    private var preview: StaticPreview?

    override var nibName: NSNib.Name? { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 820, height: 900))
    }

    func preparePreviewOfFile(at url: URL) async throws {
        let data = try Data(contentsOf: url)
        let source = String(decoding: data, as: UTF8.self)
        let html = HTMLRenderer().render(source)
        let preview = StaticPreview(themeCSS: Theme.paper.css())
        self.preview = preview
        let webView = preview.webView
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        await preview.show(html: html)
    }
}
