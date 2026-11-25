/// Word count and reading time for a piece of text.
public struct TextStats: Equatable, Sendable {
    public let words: Int
    /// Whole minutes at 230 words per minute, at least 1 for non-empty text.
    public var readingMinutes: Int {
        words == 0 ? 0 : max(1, Int((Double(words) / 230).rounded()))
    }

    public init(_ text: String) {
        words = text.split(whereSeparator: { $0.isWhitespace }).count
    }
}
