import SwiftUI
import Theming

/// Lede > Settings (⌘,): custom fonts that override the chosen typeface. Appearance, typeface and text
/// size live in the toolbar's Aa panel and the View menu.
struct SettingsView: View {
    @AppStorage(SettingsKey.bodyFont) private var bodyFont = ""
    @AppStorage(SettingsKey.headingFont) private var headingFont = ""
    @AppStorage(SettingsKey.themeID) private var themeID = Theme.paper.id

    private var typeface: Theme { Theme.builtIn.first { $0.id == themeID } ?? .paper }

    var body: some View {
        Form {
            Section {
                Picker("Headings", selection: $headingFont) {
                    ForEach(FontChoice.heading) { Text(label(for: $0, default: typeface.fonts.heading)).tag($0.id) }
                }
                Picker("Body text", selection: $bodyFont) {
                    ForEach(FontChoice.body) { Text(label(for: $0, default: typeface.fonts.body)).tag($0.id) }
                }
            } header: {
                Text("Custom fonts")
            } footer: {
                Text("These override the \(typeface.name) typeface. Pick \(typeface.name)'s own font to go back.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(for choice: FontChoice, default stack: String) -> String {
        guard choice.id.isEmpty else { return choice.name }
        return "\(typeface.name)'s font (\(FontChoice.family(cssStack: stack) ?? "System"))"
    }
}
