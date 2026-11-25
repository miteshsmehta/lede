import Foundation

/// A reader-selectable font that overrides the theme's heading or body face.
/// Every bundled family is registered by `BundledFonts` and declared in base.css.
struct FontChoice: Identifiable, Hashable {
    let id: String
    let name: String
    let css: String

    static let themeDefault = FontChoice(id: "", name: "Theme Default", css: "")

    static let body: [FontChoice] = [
        .themeDefault,
        FontChoice(id: "alegreya", name: "Alegreya", css: "\"Alegreya\", ui-serif, Georgia, serif"),
        FontChoice(id: "literata", name: "Literata", css: "\"Literata\", ui-serif, Georgia, serif"),
        FontChoice(id: "source-serif", name: "Source Serif 4", css: "\"Source Serif 4\", ui-serif, Georgia, serif"),
        FontChoice(id: "new-york", name: "New York", css: "ui-serif, Georgia, serif"),
        FontChoice(id: "manrope", name: "Manrope", css: "\"Manrope\", -apple-system, sans-serif"),
        FontChoice(id: "sf-pro", name: "SF Pro", css: "-apple-system, system-ui, sans-serif"),
    ]

    static let heading: [FontChoice] = [
        .themeDefault,
        FontChoice(id: "outfit", name: "Outfit", css: "\"Outfit\", -apple-system, sans-serif"),
        FontChoice(id: "manrope", name: "Manrope", css: "\"Manrope\", -apple-system, sans-serif"),
        FontChoice(id: "jakarta", name: "Plus Jakarta Sans", css: "\"Plus Jakarta Sans\", -apple-system, sans-serif"),
        FontChoice(id: "sf-pro", name: "SF Pro", css: "-apple-system, system-ui, sans-serif"),
        FontChoice(id: "new-york", name: "New York", css: "ui-serif, Georgia, serif"),
    ]

    /// First real family in a CSS font stack, for use in native UI; nil for system stacks.
    static func family(cssStack: String) -> String? {
        guard let first = cssStack.split(separator: ",").first else { return nil }
        let name = first.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        return name.isEmpty || name.hasPrefix("-") || name.hasPrefix("ui-") || name == "system-ui" ? nil : name
    }

    /// CSS appended after the theme's variables so a chosen font wins in light and dark mode.
    static func overrideCSS(bodyID: String, headingID: String) -> String {
        var vars: [String] = []
        if let body = body.first(where: { $0.id == bodyID && !$0.css.isEmpty }) {
            vars.append("--font-body: \(body.css);")
        }
        if let heading = heading.first(where: { $0.id == headingID && !$0.css.isEmpty }) {
            vars.append("--font-heading: \(heading.css);")
        }
        return vars.isEmpty ? "" : "\n:root { \(vars.joined(separator: " ")) }\n"
    }
}

/// Text zoom shared by the editor and the preview.
enum Zoom {
    static let range: ClosedRange<Double> = 0.7...2.0
    static let step = 0.1
    static let editorBaseSize = 14.0

    static func clamp(_ value: Double) -> Double {
        let rounded = (value * 10).rounded() / 10
        return min(max(rounded, range.lowerBound), range.upperBound)
    }
}
