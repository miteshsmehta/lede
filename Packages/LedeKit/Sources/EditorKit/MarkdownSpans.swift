import Foundation
import Markdown
import MarkdownCore

/// A styled region of Markdown source, as a UTF-16 range for NSTextStorage.
public struct MarkdownSpan: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case heading(level: Int)
        case emphasis
        case strong
        case strikethrough
        case inlineCode
        case codeBlock
        case link
        case blockQuote
        case frontMatter
    }

    public let kind: Kind
    public let range: NSRange
}

/// Finds styled regions in Markdown source using the real parser (no regexes).
public enum MarkdownSpans {
    public static func spans(in text: String) -> [MarkdownSpan] {
        let document = MarkdownParser().parse(text)
        var collector = Collector(converter: RangeConverter(text: text))
        collector.visit(document)
        if let matter = FrontMatter.parse(text) {
            let end = LineIndex(text).offset(ofLine: matter.lineCount + 1)
            let length = min(end, (text as NSString).length)
            collector.spans.insert(MarkdownSpan(kind: .frontMatter, range: NSRange(location: 0, length: length)), at: 0)
        }
        return collector.spans
    }

    private struct Collector: MarkupWalker {
        let converter: RangeConverter
        var spans: [MarkdownSpan] = []

        mutating func add(_ kind: MarkdownSpan.Kind, _ markup: Markup) {
            if let range = markup.range, let nsRange = converter.nsRange(range) {
                spans.append(MarkdownSpan(kind: kind, range: nsRange))
            }
        }

        mutating func visitHeading(_ heading: Heading) {
            add(.heading(level: heading.level), heading)
            descendInto(heading)
        }

        mutating func visitEmphasis(_ emphasis: Emphasis) {
            add(.emphasis, emphasis)
            descendInto(emphasis)
        }

        mutating func visitStrong(_ strong: Strong) {
            add(.strong, strong)
            descendInto(strong)
        }

        mutating func visitStrikethrough(_ strikethrough: Strikethrough) {
            add(.strikethrough, strikethrough)
            descendInto(strikethrough)
        }

        mutating func visitInlineCode(_ inlineCode: InlineCode) {
            add(.inlineCode, inlineCode)
        }

        mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
            add(.codeBlock, codeBlock)
        }

        mutating func visitLink(_ link: Link) {
            add(.link, link)
            descendInto(link)
        }

        mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
            add(.blockQuote, blockQuote)
            descendInto(blockQuote)
        }
    }
}

/// Converts swift-markdown source locations (1-based line, 1-based UTF-8 column) to UTF-16 NSRanges.
struct RangeConverter {
    private let utf8: [UInt8]
    private let lineStarts: [Int]
    private let utf16Offsets: [Int]

    init(text: String) {
        utf8 = Array(text.utf8)
        var starts = [0]
        // utf16Offsets[i] = UTF-16 offset of UTF-8 byte i (for i at scalar boundaries), plus end.
        var offsets = [Int](repeating: 0, count: utf8.count + 1)
        var utf16 = 0
        var byte = 0
        for scalar in text.unicodeScalars {
            let width = String(scalar).utf8.count
            for k in 0..<width { offsets[byte + k] = utf16 }
            byte += width
            utf16 += scalar.utf16.count
            if scalar == "\n" { starts.append(byte) }
        }
        offsets[utf8.count] = utf16
        lineStarts = starts
        utf16Offsets = offsets
    }

    func utf16Offset(line: Int, column: Int) -> Int? {
        guard line >= 1, line <= lineStarts.count, column >= 1 else { return nil }
        let byte = min(lineStarts[line - 1] + column - 1, utf8.count)
        return utf16Offsets[byte]
    }

    func nsRange(_ range: SourceRange) -> NSRange? {
        guard let start = utf16Offset(line: range.lowerBound.line, column: range.lowerBound.column),
              let end = utf16Offset(line: range.upperBound.line, column: range.upperBound.column),
              end >= start else { return nil }
        return NSRange(location: start, length: end - start)
    }
}
