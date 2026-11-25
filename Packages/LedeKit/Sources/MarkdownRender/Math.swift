import Foundation

/// TeX math, which CommonMark doesn't know about: `$…$` inline and `$$…$$` display.
///
/// Math is pulled out of the source before parsing (so Markdown can't turn `_` or `\\` inside it into
/// emphasis or escapes) and replaced by placeholder words. After rendering, each placeholder becomes an
/// element holding the TeX, which the preview typesets with KaTeX. Code fences and code spans are left
/// alone, and line numbers are preserved.
///
/// Inline rules follow Pandoc: the opening `$` must be followed by a non-space and the closing `$`
/// preceded by a non-space and not followed by a digit, so "$5 and $10" stays text. `\$` is a dollar.
struct MathExtractor {
    struct Formula {
        let tex: String
        let display: Bool
    }

    private(set) var formulas: [Formula] = []

    static func placeholder(_ index: Int) -> String { "LEDEMATHX\(index)X" }

    /// Returns the source with formulas replaced by placeholders.
    mutating func extract(from source: String) -> String {
        guard source.contains("$") else { return source }
        var output: [String] = []
        var fence: String?
        // An open $$ block: where its placeholder goes, its indent, its TeX lines and its raw lines.
        var display: (slot: Int, indent: String, tex: [String], raw: [String])?

        for line in source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if var block = display {
                block.raw.append(line)
                if trimmed.hasSuffix("$$") {
                    block.tex.append(String(trimmed.dropLast(2)))
                    output[block.slot] = block.indent + add(block.tex.joined(separator: "\n"), display: true)
                    display = nil
                } else {
                    block.tex.append(line)
                    display = block
                }
                // Blank lines keep later line numbers in step with the editor.
                output.append("")
                continue
            }

            if let open = fence {
                if trimmed.hasPrefix(open) { fence = nil }
                output.append(line)
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fence = String(trimmed.prefix(3))
                output.append(line)
                continue
            }

            if trimmed.hasPrefix("$$") {
                let indent = String(line.prefix(while: { $0 == " " }))
                let body = trimmed.dropFirst(2)
                if body.count >= 2, body.hasSuffix("$$") {
                    output.append(indent + add(String(body.dropLast(2)), display: true))
                } else {
                    display = (output.count, indent, [String(body)], [line])
                    output.append("")
                }
                continue
            }

            output.append(extractInline(line))
        }

        // An unclosed $$ block is left as written.
        if let block = display {
            output.replaceSubrange(block.slot..., with: block.raw)
        }
        return output.joined(separator: "\n")
    }

    /// Replaces placeholders in rendered HTML with math elements.
    func apply(to html: String) -> String {
        guard !formulas.isEmpty else { return html }
        var result = html
        for (index, formula) in formulas.enumerated().reversed() {
            let tex = Footnotes.htmlEscaped(formula.tex.trimmingCharacters(in: .whitespacesAndNewlines))
            let element = formula.display
                ? "<span class=\"math display\" data-tex=\"\(tex)\"></span>"
                : "<span class=\"math\" data-tex=\"\(tex)\"></span>"
            result = result.replacingOccurrences(of: Self.placeholder(index), with: element)
        }
        return result
    }

    private mutating func add(_ tex: String, display: Bool) -> String {
        formulas.append(Formula(tex: tex, display: display))
        return Self.placeholder(formulas.count - 1)
    }

    private mutating func extractInline(_ line: String) -> String {
        guard line.contains("$") else { return line }
        let chars = Array(line)
        var out = ""
        var i = 0
        var codeTicks = 0
        while i < chars.count {
            let c = chars[i]
            if c == "`" {
                var run = 0
                while i < chars.count, chars[i] == "`" { run += 1; i += 1 }
                out += String(repeating: "`", count: run)
                codeTicks = codeTicks == 0 ? run : (codeTicks == run ? 0 : codeTicks)
                continue
            }
            if codeTicks > 0 || c != "$" || (i > 0 && chars[i - 1] == "\\") {
                out.append(c)
                i += 1
                continue
            }
            // Inline $…$ (a $$ here is mid-line display math: treat it as inline display).
            let isDouble = i + 1 < chars.count && chars[i + 1] == "$"
            let delimiter = isDouble ? 2 : 1
            let start = i + delimiter
            guard start < chars.count, !chars[start].isWhitespace,
                  let end = closing(in: chars, from: start, double: isDouble) else {
                out.append(c)
                i += 1
                continue
            }
            out += add(String(chars[start..<end]), display: isDouble)
            i = end + delimiter
        }
        return out
    }

    private func closing(in chars: [Character], from start: Int, double: Bool) -> Int? {
        var j = start
        while j < chars.count {
            if chars[j] == "\\" { j += 2; continue }
            if chars[j] == "$" {
                if double {
                    if j + 1 < chars.count, chars[j + 1] == "$", j > start { return j }
                } else if j > start, !chars[j - 1].isWhitespace, !(j + 1 < chars.count && chars[j + 1].isNumber) {
                    return j
                }
            }
            j += 1
        }
        return nil
    }
}
