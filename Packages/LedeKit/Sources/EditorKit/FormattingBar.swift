import AppKit

/// Floating toolbar shown just above the selection in the editor.
@MainActor
final class FormattingBar: NSVisualEffectView {
    var onAction: ((FormatAction) -> Void)?

    init() {
        super.init(frame: .zero)
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor.separatorColor.cgColor
        shadow = {
            let shadow = NSShadow()
            shadow.shadowBlurRadius = 8
            shadow.shadowOffset = NSSize(width: 0, height: -2)
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
            return shadow
        }()

        let groups: [[FormatAction]] = [
            [.bold, .italic, .strikethrough, .code, .link],
            [.heading1, .heading2, .quote, .bulletList],
        ]
        var views: [NSView] = []
        for (index, group) in groups.enumerated() {
            if index > 0 {
                let divider = NSBox()
                divider.boxType = .separator
                divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
                divider.heightAnchor.constraint(equalToConstant: 18).isActive = true
                views.append(divider)
            }
            views.append(contentsOf: group.map(makeButton))
        }
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        setFrameSize(fittingSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func makeButton(_ action: FormatAction) -> NSButton {
        let button: NSButton
        if let symbol = Self.symbol(for: action),
           let image = NSImage(systemSymbolName: symbol, accessibilityDescription: action.title) {
            button = NSButton(image: image, target: self, action: #selector(tapped(_:)))
        } else {
            button = NSButton(title: Self.label(for: action), target: self, action: #selector(tapped(_:)))
            button.font = .systemFont(ofSize: 12, weight: .semibold)
        }
        button.tag = action.rawValue
        button.isBordered = false
        button.bezelStyle = .accessoryBarAction
        button.toolTip = action.title
        button.setAccessibilityLabel(action.title)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 26).isActive = true
        button.heightAnchor.constraint(equalToConstant: 24).isActive = true
        return button
    }

    @objc private func tapped(_ sender: NSButton) {
        guard let action = FormatAction(rawValue: sender.tag) else { return }
        onAction?(action)
    }

    private static func symbol(for action: FormatAction) -> String? {
        switch action {
        case .bold: "bold"
        case .italic: "italic"
        case .strikethrough: "strikethrough"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .link: "link"
        case .quote: "text.quote"
        case .bulletList: "list.bullet"
        case .numberedList: "list.number"
        case .taskList: "checklist"
        case .heading1, .heading2, .heading3: nil
        }
    }

    private static func label(for action: FormatAction) -> String {
        switch action {
        case .heading1: "H1"
        case .heading2: "H2"
        case .heading3: "H3"
        default: action.title
        }
    }

    // Clicks on the bar must not steal focus or the selection from the editor.
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
