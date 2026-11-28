import AppKit
@testable import EditorKit
import MarkdownCore
import SwiftUI
import Testing
import Theming

@MainActor
@Suite struct EditorScrollTests {
    /// An editor 400 by 300 points wide, holding `text`, wired up the way the app wires it.
    private func makeEditor(_ text: String) -> (NSScrollView, NSTextView, MarkdownTextEditor.Coordinator) {
        let scrollView = MarkdownTextEditor.makeScrollableTextView()
        scrollView.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        let textView = scrollView.documentView as! NSTextView
        textView.frame.size.width = scrollView.contentSize.width
        textView.textContainerInset = NSSize(width: 28, height: 28)
        textView.string = text
        let coordinator = MarkdownTextEditor.Coordinator(text: .constant(text), style: EditorStyle(theme: .paper))
        coordinator.attach(scrollView: scrollView, textView: textView, sync: nil)
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        textView.sizeToFit()
        return (scrollView, textView, coordinator)
    }

    @Test func usesTextKit1() {
        let (_, textView, _) = makeEditor("# Title\n")
        #expect(textView.textLayoutManager == nil)
        #expect(textView.layoutManager != nil)
    }

    @Test func scrollingToALineBringsItToTheTop() {
        let text = (1...200).map { "Line \($0)" }.joined(separator: "\n")
        let (_, _, coordinator) = makeEditor(text)
        for target in [1.0, 40.0, 80.5, 120.25] {
            coordinator.scroll(to: target, placeCaret: false)
            let top = coordinator.topLine() ?? 0
            #expect(abs(top - target) < 0.05, "scrolled to \(target), top is \(top)")
        }
    }

    @Test func wrappedLinesReportFractionsAcrossTheirFragments() {
        let long = String(repeating: "word ", count: 200)
        let text = "short\n" + long + "\nafter"
        let (_, textView, coordinator) = makeEditor(text)
        let lineTwo = coordinator.line(atY: textView.textContainerOrigin.y + 200) ?? 0
        #expect(lineTwo > 2 && lineTwo < 3, "y inside the wrapped line should land between lines 2 and 3, got \(lineTwo)")
    }
}
