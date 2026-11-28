import AppKit
import SwiftUI
import Theming

/// Light, dark, or follow the system. Applies to the whole app: editor, preview and exports.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, sepia, dark
    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Auto"
        case .light: "Light"
        case .sepia: "Sepia"
        case .dark: "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .sepia: "book"
        case .dark: "moon"
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light, .sepia: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

extension Theme {
    /// "Outfit & Alegreya": the pairing's heading and body faces.
    var pairingDescription: String {
        let heading = FontChoice.family(cssStack: fonts.heading) ?? "System"
        let body = FontChoice.family(cssStack: fonts.body) ?? "System"
        return "\(heading) & \(body)"
    }
}

/// The toolbar's "Aa" panel: everything about how the page reads, in one place.
/// Appearance (light/dark), typeface pairing and text size. Finer font overrides live in Settings.
struct ReadingControls: View {
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system
    @AppStorage(SettingsKey.themeID) private var themeID = Theme.paper.id
    @AppStorage(SettingsKey.textScale) private var textScale = 1.0
    @AppStorage(SettingsKey.bodyFont) private var bodyFont = ""
    @AppStorage(SettingsKey.headingFont) private var headingFont = ""
    @AppStorage(SettingsKey.showFrontMatter) private var showFrontMatter = true
    var accent: Color

    private var hasCustomFonts: Bool { !bodyFont.isEmpty || !headingFont.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            label("Appearance")
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.bottom, 20)

            label("Typeface")
            VStack(spacing: 2) {
                ForEach(Theme.builtIn) { theme in
                    typefaceRow(theme)
                }
            }
            if hasCustomFonts {
                HStack(spacing: 6) {
                    Text("Custom fonts are overriding the typeface.")
                        .foregroundStyle(.secondary)
                    Button("Reset") {
                        bodyFont = ""
                        headingFont = ""
                    }
                    .buttonStyle(.link)
                }
                .font(.system(size: 11))
                .padding(.top, 6)
            }

            label("Text size").padding(.top, 20)
            HStack(spacing: 10) {
                stepButton("textformat.size.smaller", help: "Smaller (⌘-)") {
                    textScale = Zoom.clamp(textScale - Zoom.step)
                }
                .disabled(textScale <= Zoom.range.lowerBound)
                Text("\(Int((textScale * 100).rounded()))%")
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .frame(minWidth: 48)
                stepButton("textformat.size.larger", help: "Larger (⌘=)") {
                    textScale = Zoom.clamp(textScale + Zoom.step)
                }
                .disabled(textScale >= Zoom.range.upperBound)
                Spacer()
                if textScale != 1 {
                    Button("Reset") { textScale = 1 }
                        .buttonStyle(.link)
                        .font(.system(size: 11))
                }
            }

            Toggle(isOn: $showFrontMatter) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Front matter")
                        .font(.system(size: 13))
                    Text("Show a document's title, date and tags as a card")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(accent)
            .padding(.top, 20)

            Divider().padding(.vertical, 14)
            SettingsLink {
                Text("Custom fonts…")
            }
            .buttonStyle(.link)
            .font(.system(size: 12))
        }
        .padding(18)
        .frame(width: 300)
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .semibold))
            .tracking(1.6)
            .foregroundStyle(.secondary)
            .padding(.bottom, 8)
    }

    private func typefaceRow(_ theme: Theme) -> some View {
        let selected = theme.id == themeID
        let headingFamily = FontChoice.family(cssStack: theme.fonts.heading)
        let bodyFamily = FontChoice.family(cssStack: theme.fonts.body)
        return Button {
            themeID = theme.id
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Text("Aa")
                    .font(bodyFamily.map { .custom($0, size: 20) } ?? .system(size: 20))
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(theme.name)
                        .font(headingFamily.map { Font.custom($0, size: 14).weight(.semibold) } ?? .system(size: 14, weight: .semibold))
                    Text(theme.pairingDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? accent.opacity(0.10) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func stepButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help(help)
    }
}
