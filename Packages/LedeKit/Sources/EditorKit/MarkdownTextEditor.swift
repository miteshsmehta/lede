import AppKit
import MarkdownCore
import SwiftUI

/// A command from the app's Format menu for whichever editor has focus.
public enum EditorCommand: Sendable {
    case format(FormatAction)
    case formatTable

    public static let notification = Notification.Name("LedeEditorCommand")

    @MainActor
    public func send() {
        NotificationCenter.default.post(name: Self.notification, object: Box(self))
    }

    /// Notification objects must be classes.
    final class Box: NSObject, Sendable {
        let command: EditorCommand
        init(_ command: EditorCommand) { self.command = command }
    }
}

/// Markdown source editor backed by `NSTextView` (TextKit 1), with live, theme-aware highlighting.
public struct MarkdownTextEditor: NSViewRepresentable {
    @Binding public var text: String
    public var style: EditorStyle
    public var sync: ScrollSync?

    public init(text: Binding<String>, style: EditorStyle, sync: ScrollSync? = nil) {
        _text = text
        self.style = style
        self.sync = sync
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, style: style)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = Self.makeScrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 28, height: 28)
        textView.string = text
        context.coordinator.apply(style, to: textView)
        context.coordinator.attach(scrollView: scrollView, textView: textView, sync: sync)
        return scrollView
    }

    /// A scrollable text view on TextKit 1 (`NSLayoutManager`).
    ///
    /// TextKit 2's `NSTextView` lays out the visible lines again on the main thread for every scroll
    /// step, and keeps re-estimating the document's height as lines come into view, so the scroller
    /// jumps and scrolling stutters even on short files. TextKit 1 lays the document out once and
    /// scrolls already-drawn text (responsive scrolling), which is what makes TextEdit feel smooth.
    static func makeScrollableTextView() -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = true
        let textView = NSTextView(usingTextLayoutManager: false)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        // Very long documents lay out only what's been scrolled to.
        textView.layoutManager?.allowsNonContiguousLayout = true
        scrollView.documentView = textView
        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        if textView.string != text {
            // Replaced from outside (e.g. reloaded from disk): earlier typing undo entries refer to
            // ranges in the old text, and undoing them would raise an out-of-bounds exception.
            textView.undoManager?.removeAllActions(withTarget: textView.textStorage as Any)
            textView.undoManager?.removeAllActions(withTarget: textView)
            textView.string = text
            context.coordinator.textChanged()
            context.coordinator.rehighlight(textView)
        }
        context.coordinator.attach(scrollView: scrollView, textView: textView, sync: sync)
        context.coordinator.apply(style, to: textView)
    }

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        private var style: EditorStyle
        private var appliedStyleID: String?
        private lazy var bar: FormattingBar = {
            let bar = FormattingBar()
            bar.isHidden = true
            return bar
        }()
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?
        weak var sync: ScrollSync?
        var cachedLines: LineIndex?
        /// True while scrolling to follow the preview, so that scroll isn't reported back.
        var isFollowing = false

        init(text: Binding<String>, style: EditorStyle) {
            self.text = text
            self.style = style
        }

        // MARK: Selection toolbar

        public func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            updateBar(for: textView)
        }

        private func updateBar(for textView: NSTextView) {
            self.textView = textView
            let selection = textView.selectedRange()
            guard selection.length > 0, textView.window?.firstResponder === textView else {
                bar.isHidden = true
                return
            }
            if bar.superview !== textView {
                textView.addSubview(bar)
                bar.onAction = { [weak self] action in self?.perform(action) }
            }
            guard let layoutRect = selectionRect(in: textView, range: selection) else {
                bar.isHidden = true
                return
            }
            let size = bar.frame.size
            let visible = textView.visibleRect
            var origin = NSPoint(x: layoutRect.midX - size.width / 2, y: layoutRect.minY - size.height - 8)
            if origin.y < visible.minY + 4 {
                // No room above: show it below the selection.
                origin.y = layoutRect.maxY + 8
            }
            origin.x = min(max(origin.x, visible.minX + 6), visible.maxX - size.width - 6)
            bar.setFrameOrigin(origin)
            bar.isHidden = false
        }

        /// Bounding rect of the first line of the selection, in text view coordinates.
        private func selectionRect(in textView: NSTextView, range: NSRange) -> NSRect? {
            var actual = NSRange()
            let screenRect = textView.firstRect(forCharacterRange: range, actualRange: &actual)
            guard let window = textView.window, screenRect != .zero else { return nil }
            let windowRect = window.convertFromScreen(screenRect)
            return textView.convert(windowRect, from: nil)
        }

        private func perform(_ action: FormatAction) {
            guard let textView else { return }
            let edit = MarkdownFormatting.edit(for: action, in: textView.string, selection: textView.selectedRange())
            apply(edit, to: textView, actionName: action.title)
            updateBar(for: textView)
        }

        /// Applies an edit as one undoable change.
        private func apply(_ edit: FormatEdit, to textView: NSTextView, actionName: String?) {
            guard let storage = textView.textStorage,
                  textView.shouldChangeText(in: edit.range, replacementString: edit.text) else { return }
            storage.replaceCharacters(in: edit.range, with: edit.text)
            textView.didChangeText()
            textView.setSelectedRange(edit.selection)
            textView.scrollRangeToVisible(edit.selection)
            if let actionName { textView.undoManager?.setActionName(actionName) }
        }

        // MARK: Keys and menu commands

        public func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let text = textView.string
            let selection = textView.selectedRange()
            let edit: FormatEdit?
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                edit = ListEditing.newline(in: text, selection: selection)
            case #selector(NSResponder.insertTab(_:)):
                edit = ListEditing.indent(in: text, selection: selection, outdent: false)
            case #selector(NSResponder.insertBacktab(_:)):
                edit = ListEditing.indent(in: text, selection: selection, outdent: true)
            default:
                edit = nil
            }
            guard let edit else { return false }
            apply(edit, to: textView, actionName: nil)
            return true
        }

        /// Format menu commands arrive as a notification; only the editor that has focus acts on them.
        @objc func formatCommand(_ notification: Notification) {
            guard let textView, textView.window?.isKeyWindow == true,
                  textView.window?.firstResponder === textView,
                  let command = (notification.object as? EditorCommand.Box)?.command else { return }
            switch command {
            case .format(let action):
                perform(action)
            case .formatTable:
                guard let edit = TableFormatting.format(in: textView.string, selection: textView.selectedRange()) else {
                    NSSound.beep()
                    return
                }
                apply(edit, to: textView, actionName: "Format Table")
            }
        }

        func apply(_ newStyle: EditorStyle, to textView: NSTextView) {
            guard newStyle.id != appliedStyleID else { return }
            appliedStyleID = newStyle.id
            style = newStyle
            textView.backgroundColor = newStyle.background
            textView.insertionPointColor = newStyle.accent
            textView.typingAttributes = [.font: newStyle.font, .foregroundColor: newStyle.text, .ligature: 0]
            textView.selectedTextAttributes = [.backgroundColor: newStyle.accent.withAlphaComponent(0.22)]
            textView.enclosingScrollView?.backgroundColor = newStyle.background
            rehighlight(textView)
        }

        func rehighlight(_ textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            MarkdownHighlighter.apply(style, to: storage)
        }

        /// Above this length a full re-style takes long enough to be felt per keystroke (~10 ms at 35K
        /// characters, ~25 ms at 100K), so large documents are re-styled after a short pause instead.
        static let immediateHighlightLimit = 50_000
        private var pendingHighlight: DispatchWorkItem?

        public func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
            textChanged()
            pendingHighlight?.cancel()
            if (textView.string as NSString).length <= Self.immediateHighlightLimit {
                rehighlight(textView)
            } else {
                let work = DispatchWorkItem { [weak self, weak textView] in
                    guard let self, let textView else { return }
                    self.rehighlight(textView)
                }
                pendingHighlight = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
            }
        }
    }
}

// MARK: Scroll sync

extension MarkdownTextEditor.Coordinator {
    func attach(scrollView: NSScrollView, textView: NSTextView, sync: ScrollSync?) {
        if self.scrollView !== scrollView {
            self.scrollView = scrollView
            self.textView = textView
            scrollView.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(formatCommand(_:)),
                name: EditorCommand.notification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(boundsDidChange(_:)),
                name: NSView.boundsDidChangeNotification,
                object: scrollView.contentView
            )
        }
        guard self.sync !== sync else { return }
        self.sync = sync
        sync?.scrollEditor = { [weak self] line, animated in
            self?.scroll(to: line, placeCaret: animated)
        }
    }

    func textChanged() {
        cachedLines = nil
    }

    private var lines: LineIndex {
        if let cachedLines { return cachedLines }
        let index = LineIndex(textView?.string ?? "")
        cachedLines = index
        return index
    }

    @objc func boundsDidChange(_ notification: Notification) {
        guard !isFollowing, let line = topLine(), let textView, let scrollView else { return }
        let clip = scrollView.contentView.bounds
        let atEnd = clip.maxY >= textView.frame.height - 4
        // The eye sits about a third of the way down, but at the very top it's on the first lines:
        // ease in so the opening section is current until the page has scrolled that far.
        let reading = self.line(atY: clip.minY + min(clip.height * 0.3, max(0, clip.minY)))
        sync?.editorDidScroll(to: line, reading: reading, atEnd: atEnd)
    }

    /// Fractional source line at the top of the visible text.
    func topLine() -> Double? {
        guard let scrollView else { return nil }
        return line(atY: scrollView.contentView.bounds.minY)
    }

    /// Fractional source line at a y position in the text view.
    func line(atY viewY: CGFloat) -> Double? {
        guard let textView, let layout = textView.layoutManager, let container = textView.textContainer else { return nil }
        guard layout.numberOfGlyphs > 0 else { return 1 }
        let y = max(0, viewY - textView.textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: CGPoint(x: 0, y: y), in: container)
        let line = lines.line(atOffset: layout.characterIndexForGlyph(at: glyph))
        guard let rect = rect(ofLine: line, in: textView) else { return Double(line) }
        let fraction = rect.height > 0 ? min(max((y - rect.minY) / rect.height, 0), 0.999) : 0
        return Double(line) + fraction
    }

    /// Where a source line sits in the text container, across all its wrapped line fragments.
    private func rect(ofLine line: Int, in textView: NSTextView) -> NSRect? {
        guard let layout = textView.layoutManager else { return nil }
        let glyphCount = layout.numberOfGlyphs
        guard glyphCount > 0 else { return nil }
        let start = lines.offset(ofLine: line)
        let end = line < lines.lineCount ? lines.offset(ofLine: line + 1) : (textView.string as NSString).length
        let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: start, length: end - start), actualCharacterRange: nil)
        if glyphs.length == 0 {
            // An empty last line has no glyphs, only the extra line fragment after the final newline.
            let extra = layout.extraLineFragmentRect
            return extra.height > 0 ? extra : layout.lineFragmentRect(forGlyphAt: glyphCount - 1, effectiveRange: nil)
        }
        let first = layout.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        let last = layout.lineFragmentRect(forGlyphAt: NSMaxRange(glyphs) - 1, effectiveRange: nil)
        return first.union(last)
    }

    /// Scrolls so the given fractional source line sits at the top, without reporting back to the sync.
    func scroll(to line: Double, placeCaret: Bool) {
        guard let textView, let scrollView else { return }
        let whole = min(max(1, Int(line.rounded(.down))), lines.lineCount)
        let fraction = min(max(line - Double(whole), 0), 1)
        let offset = lines.offset(ofLine: whole)
        guard let rect = rect(ofLine: whole, in: textView) else { return }
        var y = rect.minY + CGFloat(fraction) * rect.height
        y += textView.textContainerOrigin.y
        if placeCaret {
            // Leave a little air above a heading the outline jumped to.
            y -= textView.textContainerInset.height
            textView.setSelectedRange(NSRange(location: offset, length: 0))
        }
        let clip = scrollView.contentView
        let maxY = max(0, textView.frame.height - clip.bounds.height)
        isFollowing = true
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: min(max(0, y), maxY)))
        scrollView.reflectScrolledClipView(clip)
        isFollowing = false
    }
}

