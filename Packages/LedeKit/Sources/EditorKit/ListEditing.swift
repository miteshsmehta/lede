import Foundation

/// Editing behaviour inside lists and quotes: Return continues the list (or ends it on an empty item),
/// Tab and Shift-Tab indent and outdent list items. Pure text logic, so it is unit-tested.
public enum ListEditing {
    /// A list or quote marker at the start of a line.
    struct Marker {
        /// Leading indentation.
        let indent: String
        /// The marker itself, e.g. "-", "3.", ">".
        let symbol: String
        /// Text between the marker and the content, including a task box ("[ ] ").
        let spacing: String
        let isTask: Bool
        /// Length of indent + symbol + spacing, in UTF-16 units.
        let length: Int

        var number: Int? { Int(symbol.dropLast()) }

        /// The marker for the next item: numbers count up, ticked boxes come back unticked.
        var next: String {
            var symbol = self.symbol
            if let number, let delimiter = self.symbol.last { symbol = "\(number + 1)\(delimiter)" }
            let spacing = isTask ? " [ ] " : self.spacing
            return indent + symbol + spacing
        }
    }

    static let markerPattern = try! NSRegularExpression(
        pattern: #"^([ \t]*)([-*+]|\d{1,9}[.)]|>)([ \t]+(?:\[[ xX]\][ \t]+)?)"#
    )

    static func marker(in line: String) -> Marker? {
        let ns = line as NSString
        guard let match = markerPattern.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        let spacing = ns.substring(with: match.range(at: 3))
        return Marker(
            indent: ns.substring(with: match.range(at: 1)),
            symbol: ns.substring(with: match.range(at: 2)),
            spacing: spacing,
            isTask: spacing.contains("["),
            length: match.range.length
        )
    }

    /// What Return should do at `selection`, or nil to insert a plain newline.
    public static func newline(in text: String, selection: NSRange) -> FormatEdit? {
        guard selection.length == 0 else { return nil }
        let ns = text as NSString
        let lineRange = ns.lineRange(for: NSRange(location: selection.location, length: 0))
        var lineEnd = NSMaxRange(lineRange)
        if lineEnd > lineRange.location, ns.character(at: lineEnd - 1) == 10 { lineEnd -= 1 }
        let line = ns.substring(with: NSRange(location: lineRange.location, length: lineEnd - lineRange.location))
        guard let marker = marker(in: line), !isInsideFence(text, at: lineRange.location) else { return nil }
        // Only when the caret is after the marker.
        guard selection.location >= lineRange.location + marker.length else { return nil }

        let content = (line as NSString).substring(from: marker.length).trimmingCharacters(in: .whitespaces)
        if content.isEmpty {
            // Return on an empty item ends the list: remove the marker.
            let range = NSRange(location: lineRange.location, length: lineEnd - lineRange.location)
            return FormatEdit(range: range, text: "", selection: NSRange(location: lineRange.location, length: 0))
        }
        let insertion = "\n" + marker.next
        return FormatEdit(
            range: selection,
            text: insertion,
            selection: NSRange(location: selection.location + (insertion as NSString).length, length: 0)
        )
    }

    /// What Tab (or Shift-Tab when `outdent`) should do, or nil to insert a plain tab.
    public static func indent(in text: String, selection: NSRange, outdent: Bool) -> FormatEdit? {
        let ns = text as NSString
        let linesRange = ns.lineRange(for: selection)
        var block = ns.substring(with: linesRange)
        let trailingNewline = block.hasSuffix("\n")
        if trailingNewline { block.removeLast() }
        let lines = block.components(separatedBy: "\n")
        guard lines.contains(where: { marker(in: $0).map { $0.symbol != ">" } ?? false }) else { return nil }
        guard !isInsideFence(text, at: linesRange.location) else { return nil }

        var shiftFirst = 0
        var shiftTotal = 0
        let updated = lines.enumerated().map { index, line -> String in
            guard let marker = marker(in: line), marker.symbol != ">" else { return line }
            if outdent {
                let remove = line.hasPrefix("\t") ? 1 : min(2, line.prefix(while: { $0 == " " }).count)
                if index == 0 { shiftFirst = -remove }
                shiftTotal -= remove
                return String(line.dropFirst(remove))
            }
            if index == 0 { shiftFirst = 2 }
            shiftTotal += 2
            return "  " + line
        }
        guard shiftTotal != 0 else { return outdent ? FormatEdit(range: selection, text: ns.substring(with: selection), selection: selection) : nil }
        let replacement = updated.joined(separator: "\n") + (trailingNewline ? "\n" : "")
        let start = max(linesRange.location, selection.location + shiftFirst)
        let length = max(0, selection.length + shiftTotal - shiftFirst)
        return FormatEdit(range: linesRange, text: replacement, selection: NSRange(location: start, length: selection.length == 0 ? 0 : length))
    }

    /// Whether `location` is inside a fenced code block.
    static func isInsideFence(_ text: String, at location: Int) -> Bool {
        let before = (text as NSString).substring(to: location)
        var inside = false
        for line in before.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.drop(while: { $0 == " " })
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") { inside.toggle() }
        }
        return inside
    }
}

/// Lines up the pipes of the Markdown table around the caret.
public enum TableFormatting {
    public static func format(in text: String, selection: NSRange) -> FormatEdit? {
        let ns = text as NSString
        let all = text.components(separatedBy: "\n")
        // Find the line containing the caret.
        var offset = 0
        var caretLine = 0
        for (index, line) in all.enumerated() {
            let length = (line as NSString).length + 1
            if selection.location < offset + length { caretLine = index; break }
            offset += length
            caretLine = index
        }
        func isRow(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).hasPrefix("|") }
        guard caretLine < all.count, isRow(all[caretLine]) else { return nil }
        var first = caretLine, last = caretLine
        while first > 0, isRow(all[first - 1]) { first -= 1 }
        while last + 1 < all.count, isRow(all[last + 1]) { last += 1 }
        guard last - first >= 1 else { return nil }

        let rows = all[first...last].map(cells)
        let columns = rows.map(\.count).max() ?? 0
        let isDivider = rows.map { row in row.allSatisfy { $0.range(of: #"^:?-+:?$"#, options: .regularExpression) != nil } }
        var widths = Array(repeating: 3, count: columns)
        for (r, row) in rows.enumerated() where !isDivider[r] {
            for (c, cell) in row.enumerated() { widths[c] = max(widths[c], cell.count) }
        }
        let formatted = rows.enumerated().map { r, row -> String in
            let padded = (0..<columns).map { c -> String in
                let cell = c < row.count ? row[c] : ""
                if isDivider[r] {
                    let left = cell.hasPrefix(":"), right = cell.hasSuffix(":") && cell.count > 1
                    let dashes = String(repeating: "-", count: widths[c] - (left ? 1 : 0) - (right ? 1 : 0))
                    return (left ? ":" : "") + dashes + (right ? ":" : "")
                }
                return cell + String(repeating: " ", count: widths[c] - cell.count)
            }
            return "| " + padded.joined(separator: " | ") + " |"
        }

        let startOffset = all[..<first].reduce(0) { $0 + ($1 as NSString).length + 1 }
        let original = all[first...last].joined(separator: "\n")
        let replacement = formatted.joined(separator: "\n")
        let range = NSRange(location: startOffset, length: (original as NSString).length)
        guard NSMaxRange(range) <= ns.length else { return nil }
        let caretRow = caretLine - first
        let caret = startOffset + formatted[..<caretRow].reduce(0) { $0 + ($1 as NSString).length + 1 } + 2
        return FormatEdit(range: range, text: replacement, selection: NSRange(location: caret, length: 0))
    }

    static func cells(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|"), !trimmed.hasSuffix("\\|") { trimmed.removeLast() }
        var cells: [String] = []
        var current = ""
        var previous: Character = " "
        for character in trimmed {
            if character == "|", previous != "\\" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
            previous = character
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }
}
