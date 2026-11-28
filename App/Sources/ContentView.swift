import EditorKit
import MarkdownCore
import MarkdownRender
import PreviewKit
import SwiftUI
import Theming
import os

private let reloadLog = Logger(subsystem: "com.miteshsmehta.lede", category: "reload")

enum ViewMode: String, CaseIterable, Identifiable {
    case editor, split, preview
    var id: Self { self }

    var label: String {
        switch self {
        case .editor: "Editor"
        case .split: "Split"
        case .preview: "Preview"
        }
    }

    var symbol: String {
        switch self {
        case .editor: "square.and.pencil"
        case .split: "rectangle.split.2x1"
        case .preview: "doc.richtext"
        }
    }
}

struct ContentView: View {
    @Binding var document: MarkdownDocument
    var fileURL: URL?
    @SceneStorage("viewMode") private var mode: ViewMode = .split
    @State private var renderedHTML = ""
    @AppStorage(SettingsKey.themeID) private var themeID = Theme.paper.id
    @AppStorage(SettingsKey.previewLayout) private var layout: PreviewLayout = .readable
    @AppStorage(SettingsKey.showFrontMatter) private var showFrontMatter = true
    @AppStorage(SettingsKey.textScale) private var textScale = 1.0
    @AppStorage(SettingsKey.bodyFont) private var bodyFont = ""
    @AppStorage(SettingsKey.headingFont) private var headingFont = ""
    @AppStorage(SettingsKey.syncScrolling) private var syncScrolling = true
    @AppStorage(SettingsKey.showOutline) private var showOutline = true
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system
    @State private var showReadingControls = false
    @State private var showPreviewFind = false
    @Environment(\.controlActiveState) private var controlActiveState
    @State private var findQuery = ""
    @State private var findResult = PreviewFindResult()
    @State private var findRequest: PreviewFindRequest?
    @State private var sync = ScrollSync()
    @State private var outline: [OutlineItem] = []
    @State private var stats = TextStats("")
    @State private var imageFolder: URL?
    @State private var needsImageAccess = false
    @State private var watcher: FileWatcher?
    /// The file's contents as last seen on disk; when the editor still matches it, there are no local edits.
    @State private var diskText: String?

    private var documentFolder: URL? {
        fileURL?.deletingLastPathComponent()
    }

    /// The chosen typeface, on the sepia palette when Appearance is Sepia.
    private var theme: Theme {
        let typeface = Theme.builtIn.first { $0.id == themeID } ?? .paper
        return appearance == .sepia ? typeface.onSepia() : typeface
    }

    var body: some View {
        HStack(spacing: 0) {
            if showOutline {
                OutlineSidebar(
                    items: outline,
                    sync: sync,
                    style: outlineStyle,
                    fallbackTitle: fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled",
                    stats: stats
                )
                .frame(width: 290)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            panes
        }
        .animation(.easeInOut(duration: 0.22), value: showOutline)
        .focusedSceneValue(\.exportContext, exportContext)
        .onAppear {
            sync.isEnabled = syncScrolling
            appearance.apply()
        }
        .onChange(of: appearance) { appearance.apply() }
        .onChange(of: syncScrolling) { sync.isEnabled = syncScrolling }
    }

    private var themeCSS: String {
        theme.css() + FontChoice.overrideCSS(bodyID: bodyFont, headingID: headingFont)
    }

    private var exportContext: ExportContext {
        ExportContext(html: renderedHTML, themeCSS: themeCSS, documentDirectory: imageFolder, fileURL: fileURL)
    }

    /// The heading face in use: the reader's override, else the theme's.
    private var headingFontCSS: String {
        FontChoice.heading.first { $0.id == headingFont && !$0.css.isEmpty }?.css ?? theme.fonts.heading
    }

    private var outlineStyle: OutlineStyle {
        let colors = EditorStyle(theme: theme)
        return OutlineStyle(
            background: Color(nsColor: colors.codeBackground).opacity(0.55),
            rule: Color(nsColor: colors.heading).opacity(0.08),
            heading: Color(nsColor: colors.heading),
            text: Color(nsColor: colors.text),
            muted: Color(nsColor: colors.muted),
            accent: Color(nsColor: colors.accent),
            headingFamily: FontChoice.family(cssStack: headingFontCSS),
            bodyFamily: FontChoice.family(cssStack: bodyFontCSS)
        )
    }

    private var bodyFontCSS: String {
        FontChoice.body.first { $0.id == bodyFont && !$0.css.isEmpty }?.css ?? theme.fonts.body
    }

    // MARK: Find in preview

    private func handlePreviewFind(_ note: Notification) {
        // Only the key window's document responds.
        guard let raw = (note.object as? NSNumber)?.uintValue,
              let action = NSTextFinder.Action(rawValue: Int(raw)) else { return }
        guard controlActiveState == .key else { return }
        switch action {
        case .showFindInterface, .showReplaceInterface:
            withAnimation(.easeOut(duration: 0.15)) { showPreviewFind = true }
        case .nextMatch:
            if showPreviewFind { runFind(backwards: false) }
        case .previousMatch:
            if showPreviewFind { runFind(backwards: true) }
        default:
            break
        }
    }

    private func runFind(backwards: Bool) {
        findRequest = PreviewFindRequest(query: findQuery, backwards: backwards, id: (findRequest?.id ?? 0) + 1)
    }

    private func closePreviewFind() {
        withAnimation(.easeOut(duration: 0.15)) { showPreviewFind = false }
        findRequest = PreviewFindRequest(query: "", id: (findRequest?.id ?? 0) + 1)
    }

    private var panes: some View {
        HSplitView {
            if mode != .preview {
                MarkdownTextEditor(text: $document.text, style: EditorStyle(theme: theme, size: CGFloat(Zoom.editorBaseSize * textScale)), sync: sync)
                    .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
            }
            if mode != .editor {
                MarkdownPreview(
                    html: renderedHTML,
                    themeCSS: themeCSS,
                    layout: layout,
                    documentDirectory: imageFolder,
                    scale: textScale,
                    sync: sync,
                    find: findRequest,
                    onFind: { findResult = $0 }
                )
                .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) {
                    if showPreviewFind {
                        PreviewFindBar(
                            query: $findQuery,
                            result: findResult,
                            accent: Color(nsColor: EditorStyle(theme: theme).accent),
                            onNext: { runFind(backwards: false) },
                            onPrevious: { runFind(backwards: true) },
                            onClose: closePreviewFind
                        )
                        .padding(14)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .onChange(of: findQuery) { runFind(backwards: false) }
                .onReceive(NotificationCenter.default.publisher(for: Find.previewNotification)) { note in
                    handlePreviewFind(note)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if needsImageAccess {
                        imageAccessBanner
                    }
                }
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    showOutline.toggle()
                } label: {
                    Label("Contents", systemImage: "list.bullet.indent")
                }
                .help(showOutline ? "Hide contents" : "Show contents")
            }
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $mode) {
                    ForEach(ViewMode.allCases) { mode in
                        Label(mode.label, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .help("Switch between editor, split and preview")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Picker("Width", selection: $layout) {
                        ForEach(PreviewLayout.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Width", systemImage: layout.symbol)
                }
                .help("Choose how wide the preview runs")

                Button {
                    showReadingControls.toggle()
                } label: {
                    Label("Appearance and type", systemImage: "textformat.size")
                }
                .help("Appearance, typeface and text size")
                .popover(isPresented: $showReadingControls, arrowEdge: .bottom) {
                    ReadingControls(accent: Color(nsColor: EditorStyle(theme: theme).accent))
                }
            }
        }
        .task(id: RenderKey(text: document.text, frontMatter: showFrontMatter)) {
            // Debounce re-rendering while typing.
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            renderedHTML = HTMLRenderer().render(document.text, frontMatter: showFrontMatter)
            outline = Outline.items(in: MarkdownParser().parse(document.text))
            sync.sectionLines = outline.map { $0.line ?? .max }
            stats = TextStats(document.text)
            updateImageAccess()
        }
        .onAppear { startWatching() }
        .onChange(of: fileURL) {
            imageFolder = nil
            updateImageAccess()
            startWatching()
        }
    }

    private var imageAccessBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle")
                .foregroundStyle(.secondary)
            Text("This document shows images from its folder.")
                .font(.callout)
            Spacer()
            Button("Allow Access…") {
                guard let folder = documentFolder else { return }
                imageFolder = FolderAccess.shared.requestAccess(to: folder)
                needsImageAccess = imageFolder == nil
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func startWatching() {
        guard let fileURL else {
            watcher = nil
            return
        }
        diskText = document.text
        watcher = FileWatcher(url: fileURL) { reloadFromDisk() }
    }

    /// Picks up changes made by other apps. Local edits always win: if the document has changes
    /// that aren't on disk yet, the external change is ignored rather than overwriting them.
    private func reloadFromDisk() {
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let text = String(data: data, encoding: .utf8) else {
            reloadLog.error("Could not read \(fileURL?.lastPathComponent ?? "-", privacy: .public) after a change")
            return
        }
        if text == document.text {
            diskText = text
        } else if document.text == diskText {
            document.text = text
            diskText = text
            reloadLog.notice("Reloaded \(fileURL.lastPathComponent, privacy: .public) from disk")
        } else {
            reloadLog.notice("Kept local edits; ignored outside change to \(fileURL.lastPathComponent, privacy: .public)")
        }
    }

    private func updateImageAccess() {
        guard imageFolder == nil, let folder = documentFolder, LocalImages.present(in: document.text) else {
            needsImageAccess = false
            return
        }
        imageFolder = FolderAccess.shared.accessibleDirectory(for: folder)
        needsImageAccess = imageFolder == nil
    }
}

/// What the preview's HTML depends on: re-render when either changes.
private struct RenderKey: Equatable {
    var text: String
    var frontMatter: Bool
}
