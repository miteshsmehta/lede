import Observation

/// Links the editor, the preview and the outline by source line.
///
/// Positions are fractional 1-based source lines: 12.5 means halfway through line 12. Each pane reports
/// where its top edge is and registers a handler that scrolls it to a line. Programmatic scrolls must not
/// report back, so panes ignore their own scroll events while following the other one.
@MainActor @Observable
public final class ScrollSync {
    /// Whether scrolling one pane scrolls the other. Outline jumps always move both.
    @ObservationIgnored public var isEnabled = true

    /// The source line being read in whichever pane moved last (a little below the top edge, or the
    /// end of the document once scrolled to the bottom).
    ///
    /// Not observed: it changes on almost every scroll step, and redrawing views that read it on each
    /// one made scrolling stutter. Views watch `currentSection`, which changes far less often.
    @ObservationIgnored public private(set) var currentLine = 1

    /// Index into `sectionLines` of the section being read, nil above the first one.
    public private(set) var currentSection: Int?

    /// Start line of each outline section, in document order (`Int.max` for one with no line).
    /// Set whenever the outline changes.
    @ObservationIgnored public var sectionLines: [Int] = [] {
        didSet { updateSection() }
    }

    /// Scrolls the editor to a line. Set by the editor; `animated` is a hint.
    @ObservationIgnored public var scrollEditor: (@MainActor (Double, _ animated: Bool) -> Void)?
    /// Scrolls the preview to a line. Set by the preview.
    @ObservationIgnored public var scrollPreview: (@MainActor (Double, _ animated: Bool) -> Void)?

    public init() {}

    /// - Parameters:
    ///   - line: Source line at the pane's top edge; the other pane follows this.
    ///   - reading: Source line where the eye is, about a third of the way down, if known.
    ///   - atEnd: The pane is scrolled to the bottom, so the last section counts as current.
    public func editorDidScroll(to line: Double, reading: Double? = nil, atEnd: Bool = false) {
        updateCurrent(reading ?? line, atEnd: atEnd)
        if isEnabled { scrollPreview?(line, false) }
    }

    public func previewDidScroll(to line: Double, reading: Double? = nil, atEnd: Bool = false) {
        updateCurrent(reading ?? line, atEnd: atEnd)
        if isEnabled { scrollEditor?(line, false) }
    }

    /// Moves both panes so `line` is at the top, e.g. after a click in the outline.
    public func jump(to line: Int) {
        updateCurrent(Double(line))
        scrollEditor?(Double(line), true)
        scrollPreview?(Double(line), true)
    }

    private func updateCurrent(_ line: Double, atEnd: Bool = false) {
        currentLine = atEnd ? Int.max : max(1, Int(line + 0.25))
        updateSection()
    }

    private func updateSection() {
        let section = sectionLines.lastIndex { $0 <= currentLine }
        if section != currentSection { currentSection = section }
    }
}

/// Maps between character offsets and 1-based line numbers.
public struct LineIndex: Sendable {
    /// UTF-16 offset of the start of each line.
    public private(set) var starts: [Int]

    public init(_ text: String) {
        var starts = [0]
        var offset = 0
        for unit in text.utf16 {
            offset += 1
            if unit == 10 { starts.append(offset) }
        }
        self.starts = starts
    }

    public var lineCount: Int { starts.count }

    /// UTF-16 offset where `line` (1-based) starts, clamped to the document.
    public func offset(ofLine line: Int) -> Int {
        starts[min(max(line, 1), starts.count) - 1]
    }

    /// 1-based line containing the UTF-16 `offset`.
    public func line(atOffset offset: Int) -> Int {
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return low + 1
    }
}
