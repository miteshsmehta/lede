import PreviewKit
import SwiftUI
import Theming

/// SwiftUI also declares a `PreviewLayout` (for Xcode previews); in the app it always means ours.
typealias PreviewLayout = PreviewKit.PreviewLayout

enum SettingsKey {
    static let themeID = "themeID"
    /// Before wide mode this was a Bool; read once to carry the old choice over.
    static let legacyFullWidth = "previewFullWidth"
    static let previewLayout = "previewLayout"
    static let textScale = "textScale"
    static let bodyFont = "bodyFont"
    static let headingFont = "headingFont"
    static let syncScrolling = "syncScrolling"
    static let showOutline = "showOutline"
    static let appearance = "appearance"
    static let showFrontMatter = "showFrontMatter"
}

/// Menu bar commands, all under View: appearance, typeface, contents, preview width (⌃⌘1–3) and zoom.
struct LedeCommands: Commands {
    @AppStorage(SettingsKey.themeID) private var themeID = Theme.paper.id
    @AppStorage(SettingsKey.previewLayout) private var layout: PreviewLayout = .readable
    @AppStorage(SettingsKey.textScale) private var textScale = 1.0
    @AppStorage(SettingsKey.syncScrolling) private var syncScrolling = true
    @AppStorage(SettingsKey.showOutline) private var showOutline = true
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system
    @AppStorage(SettingsKey.showFrontMatter) private var showFrontMatter = true

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
            }
            Picker("Typeface", selection: $themeID) {
                ForEach(Theme.builtIn) { theme in
                    Text("\(theme.name)  (\(theme.pairingDescription))").tag(theme.id)
                }
            }
            Divider()
            ForEach(Array(PreviewLayout.allCases.enumerated()), id: \.element) { index, option in
                Toggle(option.title, isOn: Binding(get: { layout == option }, set: { if $0 { layout = option } }))
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .control])
            }
            Toggle("Show Contents", isOn: $showOutline)
                .keyboardShortcut("s", modifiers: [.command, .control])
            Toggle("Show Front Matter", isOn: $showFrontMatter)
            Toggle("Sync Scrolling", isOn: $syncScrolling)
            Divider()
            Button("Zoom In") { textScale = Zoom.clamp(textScale + Zoom.step) }
                .keyboardShortcut("=", modifiers: .command)
                .disabled(textScale >= Zoom.range.upperBound)
            Button("Zoom Out") { textScale = Zoom.clamp(textScale - Zoom.step) }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(textScale <= Zoom.range.lowerBound)
            Button("Actual Size") { textScale = 1.0 }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(textScale == 1.0)
        }
    }
}

extension PreviewLayout {
    var symbol: String {
        switch self {
        case .readable: "text.justify"
        case .wide: "rectangle.center.inset.filled"
        case .full: "arrow.left.and.right"
        }
    }

    /// Carries over the pre-wide-mode Full Width setting once.
    static func migrateLegacySetting(_ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: SettingsKey.previewLayout) == nil,
              defaults.bool(forKey: SettingsKey.legacyFullWidth) else { return }
        defaults.set(PreviewLayout.full.rawValue, forKey: SettingsKey.previewLayout)
        defaults.removeObject(forKey: SettingsKey.legacyFullWidth)
    }
}
