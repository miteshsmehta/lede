import Foundation
import Testing
@testable import EditorKit

@Suite struct MarkdownSpansTests {
    private func substrings(_ text: String, _ kind: MarkdownSpan.Kind) -> [String] {
        let ns = text as NSString
        return MarkdownSpans.spans(in: text).filter { $0.kind == kind }.map { ns.substring(with: $0.range) }
    }

    @Test func findsHeadingsAndEmphasis() {
        let text = "# Title\n\nSome *soft* and **bold** with `code`.\n"
        #expect(substrings(text, .heading(level: 1)) == ["# Title"])
        #expect(substrings(text, .emphasis) == ["*soft*"])
        #expect(substrings(text, .strong) == ["**bold**"])
        #expect(substrings(text, .inlineCode) == ["`code`"])
    }

    @Test func handlesMultiByteCharactersBeforeSpans() {
        let text = "Café 🎉 and *après* [link](https://example.com)\n"
        #expect(substrings(text, .emphasis) == ["*après*"])
        #expect(substrings(text, .link) == ["[link](https://example.com)"])
    }

    @Test func findsFencedCodeBlocks() {
        let text = "Intro\n\n```swift\nlet x = 1\n```\n"
        let blocks = substrings(text, .codeBlock)
        #expect(blocks.count == 1)
        #expect(blocks.first?.hasPrefix("```swift") == true)
    }
}
