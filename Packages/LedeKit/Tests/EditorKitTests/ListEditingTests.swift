import EditorKit
import Foundation
import Testing

@Suite struct ListEditingTests {
    private func apply(_ edit: FormatEdit?, to text: String) -> String? {
        guard let edit else { return nil }
        return (text as NSString).replacingCharacters(in: edit.range, with: edit.text)
    }

    @Test func continuesBulletsNumbersAndTasks() {
        let bullet = "- one"
        #expect(apply(ListEditing.newline(in: bullet, selection: NSRange(location: 5, length: 0)), to: bullet) == "- one\n- ")
        let numbered = "  9. nine"
        #expect(apply(ListEditing.newline(in: numbered, selection: NSRange(location: 9, length: 0)), to: numbered) == "  9. nine\n  10. ")
        let task = "- [x] done"
        #expect(apply(ListEditing.newline(in: task, selection: NSRange(location: 10, length: 0)), to: task) == "- [x] done\n- [ ] ")
        let quote = "> said"
        #expect(apply(ListEditing.newline(in: quote, selection: NSRange(location: 6, length: 0)), to: quote) == "> said\n> ")
    }

    @Test func endsListOnEmptyItem() {
        let text = "- one\n- "
        #expect(apply(ListEditing.newline(in: text, selection: NSRange(location: 8, length: 0)), to: text) == "- one\n")
    }

    @Test func leavesPlainTextAndCodeAlone() {
        #expect(ListEditing.newline(in: "hello", selection: NSRange(location: 5, length: 0)) == nil)
        let code = "```\n- not a list"
        #expect(ListEditing.newline(in: code, selection: NSRange(location: 16, length: 0)) == nil)
    }

    @Test func indentsAndOutdentsListItems() {
        let text = "- a\n- b"
        let indented = apply(ListEditing.indent(in: text, selection: NSRange(location: 6, length: 0), outdent: false), to: text)
        #expect(indented == "- a\n  - b")
        let outdented = apply(ListEditing.indent(in: "- a\n  - b", selection: NSRange(location: 8, length: 0), outdent: true), to: "- a\n  - b")
        #expect(outdented == "- a\n- b")
        #expect(ListEditing.indent(in: "plain", selection: NSRange(location: 2, length: 0), outdent: false) == nil)
    }
}

@Suite struct TableFormattingTests {
    @Test func alignsColumns() {
        let text = "Intro\n|a|bb|\n|-|:-:|\n|ccc|d|\nEnd"
        let edit = TableFormatting.format(in: text, selection: NSRange(location: 8, length: 0))
        let result = edit.map { (text as NSString).replacingCharacters(in: $0.range, with: $0.text) }
        #expect(result == "Intro\n| a   | bb  |\n| --- | :-: |\n| ccc | d   |\nEnd")
    }

    @Test func ignoresNonTables() {
        #expect(TableFormatting.format(in: "no table", selection: NSRange(location: 1, length: 0)) == nil)
    }
}
