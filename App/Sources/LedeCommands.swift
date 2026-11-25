import SwiftUI
import Theming

enum SettingsKey {
    static let themeID = "themeID"
    static let fullWidth = "previewFullWidth"
    static let textScale = "textScale"
    static let bodyFont = "bodyFont"
    static let headingFont = "headingFont"
    static let syncScrolling = "syncScrolling"
    static let showOutline = "showOutline"
}

/// Menu bar commands: View > Full Width (⌃⌘W), zoom (⌘= ⌘- ⌘0) and a Theme menu.
struct LedeCommands: Commands {
    @AppStorage(SettingsKey.themeID) private var themeID = Theme.paper.id
    @AppStorage(SettingsKey.fullWidth) private var fullWidth = false
    @AppStorage(SettingsKey.textScale) private var textScale = 1.0
    @AppStorage(SettingsKey.syncScrolling) private var syncScrolling = true
    @AppStorage(SettingsKey.showOutline) private var showOutline = true

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Toggle("Full Width Preview", isOn: $fullWidth)
                .keyboardShortcut("w", modifiers: [.command, .control])
            Toggle("Show Contents", isOn: $showOutline)
                .keyboardShortcut("s", modifiers: [.command, .control])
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
        CommandMenu("Theme") {
            Picker("Theme", selection: $themeID) {
                ForEach(Theme.builtIn) { theme in
                    Text(theme.name).tag(theme.id)
                }
            }
            .pickerStyle(.inline)
        }
    }
}
