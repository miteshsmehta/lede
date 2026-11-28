import PreviewKit
import SwiftUI

/// A small find field floating over the preview (⌘F when the preview has focus).
struct PreviewFindBar: View {
    @Binding var query: String
    var result: PreviewFindResult
    var accent: Color
    var onNext: () -> Void
    var onPrevious: () -> Void
    var onClose: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Find in preview", text: $query)
                .textFieldStyle(.plain)
                .focused($focused)
                .frame(width: 180)
                .onSubmit(onNext)
            if !query.isEmpty {
                Text(result.count == 0 ? "No matches" : "\(result.current) of \(result.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(result.count == 0 ? AnyShapeStyle(.red.opacity(0.8)) : AnyShapeStyle(.secondary))
                    .monospacedDigit()
            }
            Button(action: onPrevious) { Image(systemName: "chevron.up") }
                .help("Previous (⇧⌘G)")
                .disabled(result.count == 0)
            Button(action: onNext) { Image(systemName: "chevron.down") }
                .help("Next (⌘G)")
                .disabled(result.count == 0)
            Button(action: onClose) { Image(systemName: "xmark") }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(accent.opacity(0.35)))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .onAppear { focused = true }
    }
}
