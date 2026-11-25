import Foundation

/// GitHub-style footnotes, which swift-markdown does not parse yet.
///
/// Definitions (`[^id]: text`, one line each, outside code fences) are pulled out of the source before
/// parsing. References (`[^id]`) in the rendered HTML become superscript links, skipping `<pre>`/`<code>`,
/// and the notes are appended as a numbered list.
struct Footnotes {
    struct Definition {
        let id: String
        let markdown: String
    }

    private(set) var definitions: [Definition] = []

    /// Returns the source with footnote definitions blanked out (kept as empty lines so source line
    /// numbers still match the editor).
    mutating func extract(from source: String) -> String {
        var kept: [Substring] = []
        var inFence = false
        for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.drop(while: { $0 == " " })
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
            }
            if !inFence, let definition = Self.parseDefinition(line) {
                definitions.append(definition)
                kept.append("")
                continue
            }
            kept.append(line)
        }
        return kept.joined(separator: "\n")
    }

    /// Replaces references in rendered HTML and appends the notes section.
    func apply(to html: String, renderInline: (String) -> String) -> String {
        guard !definitions.isEmpty else { return html }
        var numbers: [String: Int] = [:]
        for definition in definitions where numbers[definition.id] == nil {
            numbers[definition.id] = numbers.count + 1
        }

        var output = ""
        var rest = Substring(html)
        // Walk the HTML, copying <pre>…</pre> and <code>…</code> untouched.
        while let open = rest.range(of: "<(pre|code)[ >]", options: .regularExpression) {
            output += replaceReferences(in: rest[..<open.lowerBound], numbers: numbers)
            let tag = rest[open].hasPrefix("<pre") ? "</pre>" : "</code>"
            if let close = rest.range(of: tag, range: open.upperBound..<rest.endIndex) {
                output += rest[open.lowerBound..<close.upperBound]
                rest = rest[close.upperBound...]
            } else {
                output += rest[open.lowerBound...]
                rest = ""
            }
        }
        output += replaceReferences(in: rest, numbers: numbers)

        output += "<section class=\"footnotes\"><hr /><ol>\n"
        for definition in definitions {
            guard let number = numbers[definition.id] else { continue }
            let body = renderInline(definition.markdown)
            output += "<li id=\"fn-\(number)\">\(body) <a href=\"#fnref-\(number)\" class=\"footnote-back\">↩</a></li>\n"
        }
        output += "</ol></section>\n"
        return output
    }

    private func replaceReferences(in text: Substring, numbers: [String: Int]) -> String {
        var result = String(text)
        for (id, number) in numbers {
            let escaped = Self.htmlEscaped(id)
            result = result.replacingOccurrences(
                of: "[^\(escaped)]",
                with: "<sup class=\"footnote-ref\"><a href=\"#fn-\(number)\" id=\"fnref-\(number)\">\(number)</a></sup>"
            )
        }
        return result
    }

    static func parseDefinition(_ line: Substring) -> Definition? {
        guard line.hasPrefix("[^"), let close = line.range(of: "]:") else { return nil }
        let id = line[line.index(line.startIndex, offsetBy: 2)..<close.lowerBound]
        guard !id.isEmpty, !id.contains("]") else { return nil }
        let text = line[close.upperBound...].trimmingCharacters(in: .whitespaces)
        return Definition(id: String(id), markdown: text)
    }

    static func htmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
