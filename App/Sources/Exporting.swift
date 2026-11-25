import AppKit
import PreviewKit
import SwiftUI
import UniformTypeIdentifiers

/// What the File menu needs from the focused document window to print and export it.
struct ExportContext {
    let html: String
    let themeCSS: String
    let documentDirectory: URL?
    let fileURL: URL?

    var title: String {
        fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
    }

    @MainActor
    func printDocument() {
        run { exporter in try await exporter.print(from: NSApp.keyWindow) }
    }

    @MainActor
    func exportPDF() {
        choose(type: .pdf) { url in
            run { exporter in try await exporter.writePDF(to: url) }
        }
    }

    @MainActor
    func exportHTML() {
        choose(type: .html) { url in
            run { exporter in
                let page = try await exporter.standaloneHTML()
                try page.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }

    @MainActor
    private func choose(type: UTType, then save: @escaping @MainActor (URL) -> Void) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = title + "." + (type.preferredFilenameExtension ?? "")
        if let folder = fileURL?.deletingLastPathComponent() { panel.directoryURL = folder }
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { save(url) }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: handler)
        } else {
            handler(panel.runModal())
        }
    }

    @MainActor
    private func run(_ work: @escaping @MainActor (DocumentExporter) async throws -> Void) {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let exporter = DocumentExporter(
            html: html,
            themeCSS: themeCSS,
            documentDirectory: documentDirectory,
            title: title,
            dark: dark
        )
        let window = NSApp.keyWindow
        Task { @MainActor in
            defer { exporter.close() }
            do {
                try await work(exporter)
            } catch {
                let alert = NSAlert(error: error)
                if let window { alert.beginSheetModal(for: window, completionHandler: nil) } else { alert.runModal() }
            }
        }
    }
}

struct ExportContextKey: FocusedValueKey {
    typealias Value = ExportContext
}

extension FocusedValues {
    var exportContext: ExportContext? {
        get { self[ExportContextKey.self] }
        set { self[ExportContextKey.self] = newValue }
    }
}

/// File > Print (⌘P), Export as PDF (⇧⌘E) and Export as HTML.
struct ExportCommands: Commands {
    @FocusedValue(\.exportContext) private var context

    var body: some Commands {
        CommandGroup(replacing: .printItem) {
            Button("Print…") { context?.printDocument() }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(context == nil)
        }
        CommandGroup(after: .importExport) {
            Button("Export as PDF…") { context?.exportPDF() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(context == nil)
            Button("Export as HTML…") { context?.exportHTML() }
                .disabled(context == nil)
        }
    }
}
