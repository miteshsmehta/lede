import MarkdownCore
import SwiftUI

/// Colors and faces the outline borrows from the current theme, so it reads as part of the page
/// rather than as system chrome.
struct OutlineStyle {
    var background: Color
    var rule: Color
    var heading: Color
    var text: Color
    var muted: Color
    var accent: Color
    /// Theme heading family (or the reader's override); nil falls back to the system font.
    var headingFamily: String?
    /// Theme body family, used for the italic reading-time line.
    var bodyFamily: String?

    func headingFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        headingFamily.map { Font.custom($0, size: size).weight(weight) } ?? .system(size: size, weight: weight)
    }

    func bodyItalic(_ size: CGFloat) -> Font {
        (bodyFamily.map { Font.custom($0, size: size) } ?? .system(size: size)).italic()
    }
}

/// The document's contents as an editorial margin: the title in the theme's heading face with an italic
/// reading time, a short accent rule, numbered sections with their subsections, and a reading-progress
/// line at the foot. The section you're reading is set in the accent; click one to jump to it.
struct OutlineSidebar: View {
    let items: [OutlineItem]
    let sync: ScrollSync
    var style: OutlineStyle
    var fallbackTitle: String
    var stats: TextStats
    var lineCount: Int

    @State private var hovered: Int?

    private struct OutlineRow {
        let index: Int
        let item: OutlineItem
        let depth: Int
        /// 1-based number for top-level sections.
        let number: Int?
    }

    /// A lone first heading at the top level is the document's title, not a section.
    private var outline: (title: String?, sections: [OutlineRow]) {
        var list = Array(items.enumerated())
        var title: String?
        let topLevel = items.map(\.level).min() ?? 1
        if let first = items.first, first.level == topLevel, items.filter({ $0.level == topLevel }).count == 1 {
            title = first.title
            list.removeFirst()
        }
        // Depth follows structure, not raw levels, so an H5 under an H2 sits one step in, not three.
        var stack: [Int] = []
        var number = 0
        let sections = list.map { index, item in
            while let last = stack.last, last >= item.level { stack.removeLast() }
            let depth = min(stack.count, 2)
            stack.append(item.level)
            if depth == 0 { number += 1 }
            return OutlineRow(index: index, item: item, depth: depth, number: depth == 0 ? number : nil)
        }
        return (title, sections)
    }

    private var currentIndex: Int? {
        let line = sync.currentLine
        return items.lastIndex { ($0.line ?? .max) <= line }
    }

    var body: some View {
        let outline = outline
        let current = currentIndex
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(title: outline.title)
                    Capsule()
                        .fill(style.accent)
                        .frame(width: 22, height: 2)
                        .padding(.top, 18)
                        .padding(.bottom, 26)

                    if outline.sections.isEmpty {
                        Text("Headings you add appear here.")
                            .font(style.bodyItalic(13))
                            .foregroundStyle(style.muted)
                    } else {
                        Text("CONTENTS")
                            .font(style.headingFont(9.5, .semibold))
                            .tracking(2)
                            .foregroundStyle(style.muted)
                            .padding(.bottom, 12)
                        ForEach(outline.sections, id: \.index) { section in
                            row(section, isCurrent: section.index == current)
                                .id(section.index)
                        }
                    }
                }
                .padding(.leading, 26)
                .padding(.trailing, 18)
                .padding(.top, 30)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .onChange(of: current) { _, index in
                guard let index else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(index, anchor: .center) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { progressFooter }
        .background(style.background)
        .overlay(alignment: .trailing) {
            Rectangle().fill(style.rule).frame(width: 1)
        }
    }

    // MARK: Parts

    private func header(title: String?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title ?? fallbackTitle)
                .font(style.headingFont(21, .semibold))
                .foregroundStyle(style.heading)
                .lineSpacing(1)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture { if title != nil, let line = items.first?.line { sync.jump(to: line) } }
            if stats.words > 0 {
                Text("\(stats.readingMinutes) min read · \(stats.words.formatted()) words")
                    .font(style.bodyItalic(13))
                    .foregroundStyle(style.muted)
            }
        }
    }

    private func row(_ section: OutlineRow, isCurrent: Bool) -> some View {
        let isHovered = hovered == section.index
        return Button {
            if let line = section.item.line { sync.jump(to: line) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if let number = section.number {
                    Text(String(format: "%02d", number))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(isCurrent ? style.accent : style.muted.opacity(0.8))
                        .frame(width: 18, alignment: .leading)
                } else {
                    // Subsections align with their parent's title, one step in per level.
                    Color.clear.frame(width: 18 + CGFloat(section.depth - 1) * 12, height: 1)
                }
                Text(section.item.title)
                    .font(font(for: section, isCurrent: isCurrent))
                    .foregroundStyle(color(for: section, isCurrent: isCurrent, isHovered: isHovered))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.top, section.depth == 0 ? 9 : 4)
            .padding(.bottom, section.depth == 0 ? 3 : 4)
            .overlay(alignment: .leading) {
                // A short accent mark in the margin beside the current section.
                Capsule()
                    .fill(style.accent)
                    .frame(width: 2.5, height: 15)
                    .offset(x: -14, y: section.depth == 0 ? 3 : 0)
                    .opacity(isCurrent ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = section.index } else if hovered == section.index { hovered = nil }
        }
        .help(section.item.title)
        .animation(.easeOut(duration: 0.18), value: isCurrent)
    }

    private func font(for section: OutlineRow, isCurrent: Bool) -> Font {
        switch section.depth {
        case 0: style.headingFont(14, isCurrent ? .semibold : .medium)
        case 1: style.headingFont(13, isCurrent ? .medium : .regular)
        default: style.headingFont(12.5, isCurrent ? .medium : .regular)
        }
    }

    private func color(for section: OutlineRow, isCurrent: Bool, isHovered: Bool) -> Color {
        if isCurrent { return style.accent }
        if isHovered { return style.heading }
        switch section.depth {
        case 0: return style.heading
        case 1: return style.text
        default: return style.muted
        }
    }

    /// Reading progress through the document, from the line at the top of the view.
    private var progressFooter: some View {
        let fraction = lineCount > 1 ? min(1, max(0, Double(sync.currentLine - 1) / Double(lineCount - 1))) : 0
        let left = max(0, Int((Double(stats.readingMinutes) * (1 - fraction)).rounded()))
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(style.rule)
                    Rectangle().fill(style.accent)
                        .frame(width: max(2, geometry.size.width * fraction))
                }
            }
            .frame(height: 2)
            HStack {
                Text("\(Int((fraction * 100).rounded()))% read")
                Spacer()
                Text(left > 0 ? "\(left) min left" : "Finished")
            }
            .font(style.bodyItalic(12))
            .foregroundStyle(style.muted)
            .monospacedDigit()
        }
        .padding(.leading, 26)
        .padding(.trailing, 18)
        .padding(.vertical, 16)
        .background(style.background)
        .opacity(stats.words > 0 ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: fraction)
    }
}
