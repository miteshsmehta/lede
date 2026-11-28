import PreviewKit
import SwiftUI

@main
struct LedeApp: App {
    init() {
        BundledFonts.register()
        PreviewLayout.migrateLegacySetting()
    }

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            ContentView(document: file.$document, fileURL: file.fileURL)
        }
        .commands {
            LedeCommands()
            ExportCommands()
            EditingCommands()
        }
        Settings {
            SettingsView()
        }
    }
}
