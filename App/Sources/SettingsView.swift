import SwiftUI

/// Lede > Settings (⌘,): reading fonts and text size.
struct SettingsView: View {
    @AppStorage(SettingsKey.bodyFont) private var bodyFont = ""
    @AppStorage(SettingsKey.headingFont) private var headingFont = ""
    @AppStorage(SettingsKey.textScale) private var textScale = 1.0

    var body: some View {
        Form {
            Section {
                Picker("Body font", selection: $bodyFont) {
                    ForEach(FontChoice.body) { Text($0.name).tag($0.id) }
                }
                Picker("Heading font", selection: $headingFont) {
                    ForEach(FontChoice.heading) { Text($0.name).tag($0.id) }
                }
            } footer: {
                Text("Theme Default uses the pairing designed for the current theme.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Text size") {
                    HStack {
                        Slider(value: $textScale, in: Zoom.range, step: Zoom.step)
                            .frame(width: 180)
                        Text("\(Int((textScale * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}
