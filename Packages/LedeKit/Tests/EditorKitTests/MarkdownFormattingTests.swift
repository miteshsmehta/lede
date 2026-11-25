import Foundation
import Testing
@testable import EditorKit

@Suite struct MarkdownFormattingTests {
    private func run(_ action: FormatAction, _ text: String, _ selected: String) -> (String, String) {
        let ns = text as NSString
        let selection = ns.range(of: selected)
        let edit = MarkdownFormatting.edit(for: action, in: text, selection: selection)
        let result = ns.replacingCharacters(in: edit.range, with: edit.text)
        return (result, (result as NSString).substring(with: edit.selection))
    }

    @Test func boldWrapsAndUnwraps() {
        let (wrapped, sel) = run(.bold, "make this bold", "this")
        #expect(wrapped == "make **this** bold")
        #expect(sel == "this")
        let (unwrapped, _) = run(.bold, "make **this** bold", "this")
        #expect(unwrapped == "make this bold")
        let (unwrappedInside, _) = run(.bold, "make **this** bold", "**this**")
        #expect(unwrappedInside == "make this bold")
    }

    @Test func linkSelectsURLPlaceholder() {
        let (result, sel) = run(.link, "see docs here", "docs")
        #expect(result == "see [docs](url) here")
        #expect(sel == "url")
    }

    @Test func headingReplacesExistingLevel() {
        let (h1, _) = run(.heading1, "## Title\nbody", "Title")
        #expect(h1 == "# Title\nbody")
        let (plain, _) = run(.heading1, "# Title\nbody", "Title")
        #expect(plain == "Title\nbody")
    }

    @Test func bulletsEveryNonEmptyLine() {
        let (result, _) = run(.bulletList, "one\ntwo\n\nthree", "one\ntwo")
        #expect(result == "- one\n- two\n\nthree")
        let (back, _) = run(.bulletList, "- one\n- two", "one\n- two")
        #expect(back == "one\ntwo")
    }
}
