import AppKit

/// Applies Markdown styling to an editor's text storage. Re-styles the whole document, which is fast
/// enough for typical files; very large files skip highlighting to keep typing responsive.
@MainActor
enum MarkdownHighlighter {
    static let maxLength = 300_000

    static func apply(_ style: EditorStyle, to storage: NSTextStorage) {
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.setAttributes([.font: style.font, .foregroundColor: style.text, .ligature: 0], range: full)
        if storage.length <= maxLength {
            for span in MarkdownSpans.spans(in: storage.string) {
                guard NSMaxRange(span.range) <= storage.length else { continue }
                storage.addAttributes(attributes(for: span.kind, style: style), range: span.range)
            }
        }
        storage.endEditing()
    }

    private static func attributes(for kind: MarkdownSpan.Kind, style: EditorStyle) -> [NSAttributedString.Key: Any] {
        switch kind {
        case .heading:
            [.font: style.boldFont, .foregroundColor: style.heading]
        case .strong:
            [.font: style.boldFont, .foregroundColor: style.heading]
        case .emphasis:
            [.obliqueness: 0.18]
        case .strikethrough:
            [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: style.muted]
        case .inlineCode, .codeBlock:
            [.foregroundColor: style.code, .backgroundColor: style.codeBackground]
        case .link:
            [.foregroundColor: style.accent]
        case .blockQuote, .frontMatter:
            [.foregroundColor: style.muted]
        }
    }
}
