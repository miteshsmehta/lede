import Markdown

public enum LocalImages {
    /// True when the document references images by relative path (e.g. `./diagram.png`).
    public static func present(in source: String) -> Bool {
        var finder = Finder()
        finder.visit(MarkdownParser().parse(source))
        return finder.found
    }

    public static func isRelative(_ source: String) -> Bool {
        guard !source.isEmpty, !source.hasPrefix("/"), !source.hasPrefix("#") else { return false }
        // Anything with a URL scheme (https:, data:, file:) is not relative.
        if let colon = source.firstIndex(of: ":"), let slash = source.firstIndex(of: "/") {
            return slash < colon
        }
        return !source.contains(":")
    }

    private struct Finder: MarkupWalker {
        var found = false

        mutating func visitImage(_ image: Image) {
            if let source = image.source, LocalImages.isRelative(source) { found = true }
        }
    }
}
