import Markdown
import MarkdownCore

/// Turns Markdown into the HTML fragment shown in the preview.
///
/// Uses swift-markdown's formatter plus footnote and math passes. Each top-level block carries its source lines
/// (`data-line`, `data-end`, 1-based, end exclusive) so the preview can follow the editor and the outline.
public struct HTMLRenderer: Sendable {
    private let parser = MarkdownParser()

    public init() {}

    /// - Parameter frontMatter: show a YAML front matter block as a details card (`false` leaves it out).
    public func render(_ source: String, frontMatter: Bool = true) -> String {
        var math = MathExtractor()
        var footnotes = Footnotes()
        let body = footnotes.extract(from: math.extract(from: source))
        let html = Self.formatWithLines(parser.parse(body))
        let withNotes = footnotes.apply(to: html) { markdown in
            Self.stripParagraph(HTMLFormatter.format(parser.parse(markdown)))
        }
        let header = frontMatter ? FrontMatter.parse(source).map(Self.frontMatterHTML) ?? "" : ""
        return header + math.apply(to: withNotes)
    }

    /// Formats each top-level block on its own and tags its opening element with its source lines.
    static func formatWithLines(_ document: Document) -> String {
        var output = ""
        for block in document.children {
            let html = HTMLFormatter.format(block)
            if block is HTMLBlock {
                output += html
                continue
            }
            guard let range = block.range else {
                output += html
                continue
            }
            // Some blocks (e.g. thematic breaks) end at column 1 of the following line, i.e. their range
            // includes the trailing newline; that line is not part of the block.
            let upper = range.upperBound
            let lastLine = upper.column == 1 && upper.line > range.lowerBound.line ? upper.line - 1 : upper.line
            output += tagLines(html, start: range.lowerBound.line, end: lastLine + 1)
        }
        return output
    }

    /// Adds `data-line`/`data-end` to the first element of `html`, if it opens with one.
    static func tagLines(_ html: String, start: Int, end: Int) -> String {
        guard html.hasPrefix("<"), let second = html.dropFirst().first, second.isLetter else { return html }
        guard let nameEnd = html.dropFirst().firstIndex(where: { $0 == " " || $0 == ">" || $0 == "/" }) else {
            return html
        }
        var tagged = html
        tagged.insert(contentsOf: " data-line=\"\(start)\" data-end=\"\(end)\"", at: nameEnd)
        return tagged
    }

    /// Front matter as a details card: a `title` becomes the card's heading, other fields a list.
    static func frontMatterHTML(_ matter: FrontMatter) -> String {
        guard !matter.fields.isEmpty else { return "" }
        let escape = Footnotes.htmlEscaped
        var html = "<header class=\"front-matter\" data-line=\"1\" data-end=\"\(matter.lineCount + 1)\">"
        let titleKeys: Set<String> = ["title"]
        if let title = matter.fields.first(where: { titleKeys.contains($0.key.lowercased()) }), let value = title.values.first {
            html += "<p class=\"fm-title\">\(escape(value))</p>"
        }
        let rest = matter.fields.filter { !titleKeys.contains($0.key.lowercased()) }
        if !rest.isEmpty {
            html += "<dl>"
            for field in rest {
                let isTags = ["tags", "categories", "keywords"].contains(field.key.lowercased())
                let value = isTags
                    ? field.values.map { "<span class=\"fm-tag\">\(escape($0))</span>" }.joined()
                    : escape(field.values.joined(separator: ", "))
                html += "<div><dt>\(escape(field.key))</dt><dd>\(value)</dd></div>"
            }
            html += "</dl>"
        }
        return html + "</header>\n"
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
