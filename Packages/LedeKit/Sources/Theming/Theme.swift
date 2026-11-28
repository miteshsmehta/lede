import Foundation

/// A Lede theme: design tokens shared by the editor and the preview.
public struct Theme: Codable, Hashable, Sendable, Identifiable {
    public struct Fonts: Codable, Hashable, Sendable {
        /// CSS font stacks.
        public var heading: String
        public var body: String
        public var mono: String
        /// Body size in points.
        public var bodySize: Double
        public var lineHeight: Double
        /// Max line length as a CSS length, e.g. "34em" (~70 characters).
        public var measure: String
    }

    public struct Palette: Codable, Hashable, Sendable {
        public var background: String
        public var text: String
        public var heading: String
        public var muted: String
        public var accent: String
        public var codeBackground: String
        public var border: String
    }

    public var id: String
    public var name: String
    public var fonts: Fonts
    public var light: Palette
    public var dark: Palette

    /// CSS custom properties for both appearances; the web view follows the system setting.
    public func css() -> String {
        """
        :root {
        \(fontVariables())
        \(variables(for: light))
        }
        @media (prefers-color-scheme: dark) {
        :root {
        \(variables(for: dark))
        }
        }
        """
    }

    private func fontVariables() -> String {
        """
          --font-heading: \(fonts.heading);
          --font-body: \(fonts.body);
          --font-mono: \(fonts.mono);
          --body-size: \(fonts.bodySize)px;
          --line-height: \(fonts.lineHeight);
          --measure: \(fonts.measure);
        """
    }

    private func variables(for palette: Palette) -> String {
        """
          --bg: \(palette.background);
          --text: \(palette.text);
          --heading: \(palette.heading);
          --muted: \(palette.muted);
          --accent: \(palette.accent);
          --code-bg: \(palette.codeBackground);
          --border: \(palette.border);
        """
    }
}

public enum ThemeLoader {
    /// Loads `theme.json` from a `.mdtheme` folder.
    public static func load(from folder: URL) throws -> Theme {
        let data = try Data(contentsOf: folder.appendingPathComponent("theme.json"))
        return try JSONDecoder().decode(Theme.self, from: data)
    }

    /// Folder of a theme bundled with the app, e.g. "Paper".
    public static func bundledThemeURL(named name: String) -> URL? {
        Bundle.module.url(forResource: "\(name).mdtheme", withExtension: nil, subdirectory: "Themes")
    }
}

public extension Theme {
    /// Built-in themes, default first. They share the Paper palette and differ in type.
    static let builtIn: [Theme] = [.paper, .folio, .ledger]

    /// Light palette: navy headings, soft gray serif body, one violet accent.
    static let paperLight = Palette(
        background: "#FDFDFC",
        text: "#4F5466",
        heading: "#14152B",
        muted: "#6B7085",
        accent: "#5B3FD9",
        codeBackground: "#F3F3F6",
        border: "#E4E4EA"
    )

    /// Dark palette: deep navy page, off-white text, lighter violet.
    static let paperDark = Palette(
        background: "#14161F",
        text: "#C3C7D4",
        heading: "#F3F4F8",
        muted: "#7D8296",
        accent: "#9B8CFF",
        codeBackground: "#1C1F2B",
        border: "#2A2E3D"
    )

    /// Sepia palette: warm paper, brown-black ink, a terracotta accent. Lower contrast for long reads.
    static let sepia = Palette(
        background: "#F5EEDF",
        text: "#4D4235",
        heading: "#2A2016",
        muted: "#857561",
        accent: "#A4552F",
        codeBackground: "#ECE3D0",
        border: "#E0D4BD"
    )

    /// This typeface on the sepia palette (used in place of the light palette).
    func onSepia() -> Theme {
        var theme = self
        theme.id = id + "-sepia"
        theme.light = Self.sepia
        return theme
    }

    static let monoStack = "\"JetBrains Mono\", ui-monospace, \"SF Mono\", Menlo, monospace"

    /// Default: round geometric headings (Outfit) with a warm, literary serif (Alegreya).
    static let paper = Theme(
        id: "paper",
        name: "Paper",
        fonts: Fonts(
            heading: "\"Outfit\", -apple-system, sans-serif",
            body: "\"Alegreya\", ui-serif, Georgia, serif",
            mono: monoStack,
            bodySize: 19,
            lineHeight: 1.6,
            measure: "34em"
        ),
        light: paperLight,
        dark: paperDark
    )

    /// Crisp modern headings (Manrope) with a serif built for screen reading (Literata).
    static let folio = Theme(
        id: "folio",
        name: "Folio",
        fonts: Fonts(
            heading: "\"Manrope\", -apple-system, sans-serif",
            body: "\"Literata\", ui-serif, Georgia, serif",
            mono: monoStack,
            bodySize: 17,
            lineHeight: 1.65,
            measure: "34em"
        ),
        light: paperLight,
        dark: paperDark
    )

    /// Friendly headings (Plus Jakarta Sans) with a classic, sturdy serif (Source Serif 4).
    static let ledger = Theme(
        id: "ledger",
        name: "Ledger",
        fonts: Fonts(
            heading: "\"Plus Jakarta Sans\", -apple-system, sans-serif",
            body: "\"Source Serif 4\", ui-serif, Georgia, serif",
            mono: monoStack,
            bodySize: 18,
            lineHeight: 1.65,
            measure: "34em"
        ),
        light: paperLight,
        dark: paperDark
    )
}
