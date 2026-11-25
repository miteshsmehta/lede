import Markdown

/// One heading in a document's outline.
public struct OutlineItem: Hashable, Sendable {
    public let level: Int
    public let title: String
    /// 1-based source line of the heading, if known.
    public let line: Int?

    public init(level: Int, title: String, line: Int?) {
        self.level = level
        self.title = title
        self.line = line
    }
}

public enum Outline {
    /// Top-level headings in document order.
    public static func items(in document: Document) -> [OutlineItem] {
        document.children.compactMap { child in
            guard let heading = child as? Heading else { return nil }
            return OutlineItem(
                level: heading.level,
                title: heading.plainText,
                line: heading.range?.lowerBound.line
            )
        }
    }
}
