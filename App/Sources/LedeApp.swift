import PreviewKit
import SwiftUI

@main
struct LedeApp: App {
    init() {
        BundledFonts.register()
    }

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            ContentView(document: file.$document, fileURL: file.fileURL)
        }
        .commands {
            LedeCommands()
        }
        Settings {
            SettingsView()
        }
    }
}
