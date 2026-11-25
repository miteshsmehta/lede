import MarkdownCore
import SwiftUI

/// The document's headings; click one to bring it to the top of the editor and preview.
/// The heading you're reading is marked in the accent color.
struct OutlineSidebar: View {
    let items: [OutlineItem]
    let sync: ScrollSync
    var accent: Color

    private var minLevel: Int { items.map(\.level).min() ?? 1 }

    private var currentIndex: Int? {
        let line = sync.currentLine
        return items.lastIndex { ($0.line ?? .max) <= line } ?? (items.isEmpty ? nil : 0)
    }

    var body: some View {
        let current = currentIndex
        Group {
            if items.isEmpty {
                VStack(spacing: 6) {
                    Text("No headings")
                        .font(.callout.weight(.medium))
                    Text("Lines starting with # appear here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollViewReader { proxy in
                    List {
                        Section {
                            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                                row(item, isCurrent: index == current)
                                    .id(index)
                            }
                        } header: {
                            Text("CONTENTS")
                                .font(.caption2.weight(.semibold))
                                .tracking(1.4)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .listStyle(.sidebar)
                    .onChange(of: current) { _, index in
                        guard let index else { return }
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(index) }
                    }
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 170, ideal: 230, max: 360)
    }

    private func row(_ item: OutlineItem, isCurrent: Bool) -> some View {
        let depth = item.level - minLevel
        return Button {
            if let line = item.line { sync.jump(to: line) }
        } label: {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(isCurrent ? accent : .clear)
                    .frame(width: 2, height: 14)
                Text(item.title)
                    .font(depth == 0 ? .body.weight(.semibold) : depth == 1 ? .body : .callout)
                    .foregroundStyle(isCurrent ? accent : depth >= 2 ? .secondary : .primary)
                    .lineLimit(2)
                    .padding(.leading, CGFloat(depth) * 12)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.title)
    }
}
