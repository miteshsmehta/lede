import AppKit
import SwiftUI

/// Markdown source editor backed by `NSTextView` (TextKit 2), with live, theme-aware highlighting.
public struct MarkdownTextEditor: NSViewRepresentable {
    @Binding public var text: String
    public var style: EditorStyle

    public init(text: Binding<String>, style: EditorStyle) {
        _text = text
        self.style = style
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, style: style)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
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
        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        if textView.string != text {
            textView.string = text
            context.coordinator.rehighlight(textView)
        }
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
        private weak var textView: NSTextView?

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
            guard let textView, let storage = textView.textStorage else { return }
            let edit = MarkdownFormatting.edit(for: action, in: textView.string, selection: textView.selectedRange())
            guard textView.shouldChangeText(in: edit.range, replacementString: edit.text) else { return }
            storage.replaceCharacters(in: edit.range, with: edit.text)
            textView.didChangeText()
            textView.setSelectedRange(edit.selection)
            textView.undoManager?.setActionName(action.title)
            updateBar(for: textView)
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
