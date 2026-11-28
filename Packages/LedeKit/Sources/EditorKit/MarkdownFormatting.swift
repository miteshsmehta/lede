import Foundation

/// Formatting actions offered by the selection toolbar and the Format menu. Pure text logic, so it is unit-tested.
public enum FormatAction: Int, CaseIterable, Sendable {
    case bold, italic, strikethrough, code, link, heading1, heading2, quote, bulletList
    case heading3, numberedList, taskList

    public var title: String {
        switch self {
        case .bold: "Bold"
        case .italic: "Italic"
        case .strikethrough: "Strikethrough"
        case .code: "Code"
        case .link: "Link"
        case .heading1: "Heading 1"
        case .heading2: "Heading 2"
        case .quote: "Quote"
        case .bulletList: "Bulleted List"
        case .heading3: "Heading 3"
        case .numberedList: "Numbered List"
        case .taskList: "Task List"
        }
    }
}

/// One text replacement: put `text` in place of `range`, then select `selection`.
public struct FormatEdit: Equatable, Sendable {
    public let range: NSRange
    public let text: String
    public let selection: NSRange
}

public enum MarkdownFormatting {
    public static func edit(for action: FormatAction, in text: String, selection: NSRange) -> FormatEdit {
        switch action {
        case .bold: toggleWrap("**", text, selection)
        case .italic: toggleWrap("_", text, selection)
        case .strikethrough: toggleWrap("~~", text, selection)
        case .code: toggleWrap("`", text, selection)
        case .link: link(text, selection)
        case .heading1: toggleLinePrefix("# ", text, selection, isHeading: true)
        case .heading2: toggleLinePrefix("## ", text, selection, isHeading: true)
        case .quote: toggleLinePrefix("> ", text, selection, isHeading: false)
        case .bulletList: toggleLinePrefix("- ", text, selection, isHeading: false)
        case .heading3: toggleLinePrefix("### ", text, selection, isHeading: true)
        case .numberedList: toggleLinePrefix("1. ", text, selection, isHeading: false)
        case .taskList: toggleLinePrefix("- [ ] ", text, selection, isHeading: false)
        }
    }

    // MARK: Inline markers

    static func toggleWrap(_ marker: String, _ text: String, _ selection: NSRange) -> FormatEdit {
        let ns = text as NSString
        let m = (marker as NSString).length
        let selected = ns.substring(with: selection)

        // Markers just outside the selection: remove them.
        if selection.location >= m, NSMaxRange(selection) + m <= ns.length,
           ns.substring(with: NSRange(location: selection.location - m, length: m)) == marker,
           ns.substring(with: NSRange(location: NSMaxRange(selection), length: m)) == marker {
            return FormatEdit(
                range: NSRange(location: selection.location - m, length: selection.length + 2 * m),
                text: selected,
                selection: NSRange(location: selection.location - m, length: selection.length)
            )
        }

        // Markers inside the selection: remove them.
        if selection.length >= 2 * m, selected.hasPrefix(marker), selected.hasSuffix(marker) {
            let inner = (selected as NSString).substring(with: NSRange(location: m, length: selection.length - 2 * m))
            return FormatEdit(
                range: selection,
                text: inner,
                selection: NSRange(location: selection.location, length: (inner as NSString).length)
            )
        }

        return FormatEdit(
            range: selection,
            text: marker + selected + marker,
            selection: NSRange(location: selection.location + m, length: selection.length)
        )
    }

    static func link(_ text: String, _ selection: NSRange) -> FormatEdit {
        let selected = (text as NSString).substring(with: selection)
        let placeholder = "url"
        let replacement = "[\(selected)](\(placeholder))"
        let urlStart = selection.location + (selected as NSString).length + 3
        return FormatEdit(
            range: selection,
            text: replacement,
            selection: NSRange(location: urlStart, length: (placeholder as NSString).length)
        )
    }

    // MARK: Line prefixes

    static func toggleLinePrefix(_ prefix: String, _ text: String, _ selection: NSRange, isHeading: Bool) -> FormatEdit {
        let ns = text as NSString
        let lineRange = ns.lineRange(for: selection)
        var block = ns.substring(with: lineRange)
        let trailingNewline = block.hasSuffix("\n")
        if trailingNewline { block.removeLast() }

        let lines = block.components(separatedBy: "\n")
        let allHavePrefix = lines.allSatisfy { $0.hasPrefix(prefix) }
        let updated = lines.map { line -> String in
            if allHavePrefix {
                return String(line.dropFirst(prefix.count))
            }
            let base = isHeading ? stripHeading(line) : line
            return line.isEmpty ? line : prefix + base
        }
        let newBlock = updated.joined(separator: "\n")
        let replacement = newBlock + (trailingNewline ? "\n" : "")
        return FormatEdit(
            range: lineRange,
            text: replacement,
            selection: NSRange(location: lineRange.location, length: (newBlock as NSString).length)
        )
    }

    private static func stripHeading(_ line: String) -> String {
        guard line.hasPrefix("#") else { return line }
        let hashes = line.prefix(while: { $0 == "#" })
        let rest = line.dropFirst(hashes.count)
        return rest.hasPrefix(" ") ? String(rest.dropFirst()) : line
    }
}
