import Markdown

/// Parses Markdown source into a swift-markdown `Document` (CommonMark + GitHub extensions).
public struct MarkdownParser: Sendable {
    public init() {}

    public func parse(_ source: String) -> Document {
        Document(parsing: source)
    }
}
