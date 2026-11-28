import Markdown

/// Parses Markdown source into a swift-markdown `Document` (CommonMark + GitHub extensions).
/// Front matter is skipped (kept as blank lines, so source positions are unchanged).
public struct MarkdownParser: Sendable {
    public init() {}

    public func parse(_ source: String) -> Document {
        Document(parsing: FrontMatter.blankedOut(source))
    }
}
