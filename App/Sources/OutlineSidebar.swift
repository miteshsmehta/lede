import MarkdownCore
import SwiftUI

/// The document's table of contents, styled like a quiet page margin: the title in the theme's heading
/// face, a reading time, then the sections hung off a thin rail. The rail lights up in the accent next
/// to the section you're reading; click a section to bring it to the top of the editor and preview.
struct OutlineSidebar: View {
    let items: [OutlineItem]
    let sync: ScrollSync
    var accent: Color
    /// Font family for the title, from the theme (or the reader's override). Nil uses the system font.
    var titleFamily: String?
    var fallbackTitle: String
    var stats: TextStats
    var lineCount: Int

    @State private var hovered: Int?

    /// A lone first heading at the top level is the document's title, not a section.
    private var outline: (title: String?, sections: [(index: Int, item: OutlineItem, depth: Int)]) {
        var list = items
        var title: String?
        let topLevel = items.map(\.level).min() ?? 1
        if let first = list.first, first.level == topLevel, items.filter({ $0.level == topLevel }).count == 1 {
            title = first.title
            list.removeFirst()
        }
        // Depth follows structure, not raw levels, so an H5 under an H2 sits one step in, not three.
        var stack: [Int] = []
        let sections = list.enumerated().map { offset, item in
            while let last = stack.last, last >= item.level { stack.removeLast() }
            let depth = stack.count
            stack.append(item.level)
            return (index: offset + (title == nil ? 0 : 1), item: item, depth: min(depth, 3))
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
                        .padding(.bottom, 22)

                    if outline.sections.isEmpty {
                        Text("Headings you add will appear here.")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    } else {
                        Text("CONTENTS")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(.tertiary)
                            .padding(.bottom, 10)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(outline.sections, id: \.index) { section in
                                row(section.item, depth: section.depth, index: section.index, isCurrent: section.index == current)
                                    .id(section.index)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .onChange(of: current) { _, index in
                guard let index else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(index, anchor: .center) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { progressFooter }
        .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 380)
    }

    // MARK: Parts

    private func header(title: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title ?? fallbackTitle)
                .font(titleFont)
                .foregroundStyle(.primary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture { if title != nil, let line = items.first?.line { sync.jump(to: line) } }
            if stats.words > 0 {
                Text("\(stats.words.formatted()) words · \(stats.readingMinutes) min read")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var titleFont: Font {
        if let titleFamily { return .custom(titleFamily, size: 19).weight(.semibold) }
        return .system(size: 18, weight: .semibold)
    }

    private func row(_ item: OutlineItem, depth: Int, index: Int, isCurrent: Bool) -> some View {
        Button {
            if let line = item.line { sync.jump(to: line) }
        } label: {
            HStack(spacing: 0) {
                // The rail: a hairline through every row, an accent segment beside the current one.
                Rectangle()
                    .fill(isCurrent ? accent : Color.primary.opacity(0.09))
                    .frame(width: isCurrent ? 2 : 1)
                    .frame(width: 2, alignment: .leading)
                Text(item.title)
                    .font(font(depth: depth, isCurrent: isCurrent))
                    .foregroundStyle(color(depth: depth, isCurrent: isCurrent))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 14 + CGFloat(depth) * 13)
                    .padding(.trailing, 8)
                    .padding(.vertical, depth == 0 ? 6 : 4.5)
                Spacer(minLength: 0)
            }
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(hovered == index && !isCurrent ? 0.05 : 0))
                    .padding(.leading, 6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? index : (hovered == index ? nil : hovered) }
        .help(item.title)
        .animation(.easeOut(duration: 0.18), value: isCurrent)
    }

    private func font(depth: Int, isCurrent: Bool) -> Font {
        switch depth {
        case 0: .system(size: 13, weight: isCurrent ? .semibold : .medium)
        case 1: .system(size: 12.5, weight: isCurrent ? .medium : .regular)
        default: .system(size: 12, weight: isCurrent ? .medium : .regular)
        }
    }

    private func color(depth: Int, isCurrent: Bool) -> AnyShapeStyle {
        if isCurrent { return AnyShapeStyle(accent) }
        return depth == 0 ? AnyShapeStyle(.primary) : depth == 1 ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary)
    }

    /// Reading progress through the document, from the line at the top of the view.
    private var progressFooter: some View {
        let fraction = lineCount > 1 ? min(1, max(0, Double(sync.currentLine - 1) / Double(lineCount - 1))) : 0
        let left = max(0, Int((Double(stats.readingMinutes) * (1 - fraction)).rounded()))
        return VStack(alignment: .leading, spacing: 7) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(accent.opacity(0.85))
                        .frame(width: max(3, geometry.size.width * fraction))
                }
            }
            .frame(height: 3)
            HStack {
                Text("\(Int((fraction * 100).rounded()))%")
                Spacer()
                Text(left > 0 ? "\(left) min left" : "Done")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            .monospacedDigit()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .opacity(stats.words > 0 ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: fraction)
    }
}
