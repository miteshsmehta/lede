import AppKit
import Theming

/// Editor colors and fonts derived from a theme. Colors are dynamic, so they follow light/dark automatically.
public struct EditorStyle {
    /// Identifies the theme and size this style was built from; used to skip redundant restyling.
    public var id: String
    public var font: NSFont
    public var text: NSColor
    public var heading: NSColor
    public var muted: NSColor
    public var accent: NSColor
    public var code: NSColor
    public var codeBackground: NSColor
    public var background: NSColor

    @MainActor
    public init(theme: Theme, size: CGFloat = 14) {
        id = "\(theme.id)-\(size)"
        font = NSFontManager.shared.font(withFamily: "JetBrains Mono", traits: [], weight: 5, size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        text = .dynamic(light: theme.light.text, dark: theme.dark.text)
        heading = .dynamic(light: theme.light.heading, dark: theme.dark.heading)
        muted = .dynamic(light: theme.light.muted, dark: theme.dark.muted)
        accent = .dynamic(light: theme.light.accent, dark: theme.dark.accent)
        code = .dynamic(light: "#2F7D5B", dark: "#7FD1A8")
        codeBackground = .dynamic(light: theme.light.codeBackground, dark: theme.dark.codeBackground)
        background = .dynamic(light: theme.light.background, dark: theme.dark.background)
    }

    var boldFont: NSFont {
        NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
    }
}

extension NSColor {
    static func dynamic(light: String, dark: String) -> NSColor {
        let lightColor = NSColor(hex: light) ?? .textColor
        let darkColor = NSColor(hex: dark) ?? .textColor
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? darkColor : lightColor
        }
    }

    /// Parses "#RRGGBB".
    convenience init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
