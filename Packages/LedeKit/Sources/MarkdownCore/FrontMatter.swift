/// YAML front matter: a `---` line at the very top, `key: value` lines, and a closing `---` (or `...`).
///
/// Lede shows it as a quiet details card rather than as text, and hides it from the Markdown parser
/// (otherwise `---` would read as a rule or a setext heading). Only the simple YAML that front matter
/// uses in practice is understood: scalars, `[a, b]` lists and `- item` lists.
public struct FrontMatter: Equatable, Sendable {
    public struct Field: Equatable, Sendable {
        public let key: String
        public let values: [String]
    }

    public let fields: [Field]
    /// Number of source lines the block covers, including both fences.
    public let lineCount: Int

    /// Finds front matter at the start of `source`.
    public static func parse(_ source: String) -> FrontMatter? {
        guard source.hasPrefix("---") else { return nil }
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map {
            $0.hasSuffix("\r") ? String($0.dropLast()) : String($0)
        }
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---",
              let close = lines.dropFirst().firstIndex(where: {
                  let line = $0.trimmingCharacters(in: .whitespaces)
                  return line == "---" || line == "..."
              }) else { return nil }
        let body = lines[1..<close]
        var fields: [Field] = []
        var pendingKey: String?
        var pendingItems: [String] = []

        func flush() {
            if let key = pendingKey { fields.append(Field(key: key, values: pendingItems)) }
            pendingKey = nil
            pendingItems = []
        }

        for raw in body {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("- "), pendingKey != nil {
                pendingItems.append(unquote(String(line.dropFirst(2))))
                continue
            }
            guard !raw.hasPrefix(" "), let colon = line.firstIndex(of: ":") else { continue }
            flush()
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if value.isEmpty {
                pendingKey = key
            } else if value.hasPrefix("["), value.hasSuffix("]") {
                let items = value.dropFirst().dropLast().split(separator: ",").map {
                    unquote($0.trimmingCharacters(in: .whitespaces))
                }
                fields.append(Field(key: key, values: items.filter { !$0.isEmpty }))
            } else {
                fields.append(Field(key: key, values: [unquote(value)]))
            }
        }
        flush()
        return FrontMatter(fields: fields, lineCount: close + 1)
    }

    /// The source with the front matter replaced by blank lines, so line numbers stay the same.
    public static func blankedOut(_ source: String) -> String {
        guard let matter = parse(source) else { return source }
        var lines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for index in 0..<min(matter.lineCount, lines.count) { lines[index] = "" }
        return lines.joined(separator: "\n")
    }

    private static func unquote(_ value: String) -> String {
        if value.count >= 2, let first = value.first, let last = value.last,
           (first == "\"" && last == "\"") || (first == "'" && last == "'") {
            return String(value.dropFirst().dropLast())
        }
        return value
    }
}
