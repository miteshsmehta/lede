import Markdown
import MarkdownCore

/// Turns Markdown into the HTML fragment shown in the preview.
///
/// Uses swift-markdown's formatter plus a footnotes pass. A custom walker will later add
/// source-line attributes for scroll sync.
public struct HTMLRenderer: Sendable {
    private let parser = MarkdownParser()

    public init() {}

    public func render(_ source: String) -> String {
        var footnotes = Footnotes()
        let body = footnotes.extract(from: source)
        let html = HTMLFormatter.format(parser.parse(body))
        return footnotes.apply(to: html) { markdown in
            Self.stripParagraph(HTMLFormatter.format(parser.parse(markdown)))
        }
    }

    /// Unwraps a single `<p>…</p>` so a footnote reads inline.
    static func stripParagraph(_ html: String) -> String {
        var text = html.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("<p>"), text.hasSuffix("</p>") {
            text = String(text.dropFirst(3).dropLast(4))
        }
        return text
    }
}
