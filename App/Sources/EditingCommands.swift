import AppKit
import EditorKit
import SwiftUI

/// Format menu (Markdown shortcuts for the focused editor) and Edit > Find.
struct EditingCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .textFormatting) {
            item("Bold", .bold, "b")
            item("Italic", .italic, "i")
            item("Strikethrough", .strikethrough, "x", [.command, .shift])
            item("Inline Code", .code, "c", [.command, .option])
            item("Link", .link, "k")
            Divider()
            item("Heading 1", .heading1, "1", [.command, .option])
            item("Heading 2", .heading2, "2", [.command, .option])
            item("Heading 3", .heading3, "3", [.command, .option])
            item("Quote", .quote, "'")
            Divider()
            item("Bulleted List", .bulletList, "8", [.command, .shift])
            item("Numbered List", .numberedList, "7", [.command, .shift])
            item("Task List", .taskList, "9", [.command, .shift])
            Divider()
            Button("Format Table") { EditorCommand.formatTable.send() }
                .keyboardShortcut("t", modifiers: [.command, .option])
        }
        CommandGroup(after: .textEditing) {
            Menu("Find") {
                Button("Find…") { Find.run(.showFindInterface) }
                    .keyboardShortcut("f")
                Button("Find and Replace…") { Find.run(.showReplaceInterface) }
                    .keyboardShortcut("f", modifiers: [.command, .option])
                Button("Find Next") { Find.run(.nextMatch) }
                    .keyboardShortcut("g")
                Button("Find Previous") { Find.run(.previousMatch) }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button("Use Selection for Find") { Find.run(.setSearchString) }
                    .keyboardShortcut("e")
            }
        }
    }

    private func item(
        _ title: String,
        _ action: FormatAction,
        _ key: KeyEquivalent,
        _ modifiers: EventModifiers = .command
    ) -> some View {
        Button(title) { EditorCommand.format(action).send() }
            .keyboardShortcut(key, modifiers: modifiers)
    }
}

/// Routes Find to the editor's find bar when the editor has focus, otherwise to the preview's.
@MainActor
enum Find {
    static let previewNotification = Notification.Name("LedePreviewFind")

    static func run(_ action: NSTextFinder.Action) {
        if let textView = NSApp.keyWindow?.firstResponder as? NSTextView, textView.isEditable {
            let sender = NSMenuItem()
            sender.tag = action.rawValue
            textView.performTextFinderAction(sender)
            return
        }
        NotificationCenter.default.post(name: previewNotification, object: NSNumber(value: action.rawValue))
    }
}
