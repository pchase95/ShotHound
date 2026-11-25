import AppKit

/// The strip above the canvas: color well, Save (immediately next to it), Copy,
/// Undo, pen width and a transient status label.
@MainActor
final class EditorToolbarView: NSView {
    static let height: CGFloat = 44

    var onColorChange: ((RGBAColor) -> Void)?
    var onWidthChange: ((CGFloat) -> Void)?
    var onSave: (() -> Void)?
    var onCopy: (() -> Void)?
    var onUndo: (() -> Void)?

    private static let widthPresets: [(title: String, points: CGFloat)] = [
        ("Thin", 2), ("Medium", 4), ("Thick", 8),
    ]

    private let colorWell: NSColorWell
    private let saveButton: NSButton
    private let copyButton: NSButton
    private let undoButton: NSButton
    private let widthControl: NSSegmentedControl
    private let statusLabel: NSTextField
    private var statusGeneration = 0

    var undoEnabled: Bool {
        get { undoButton.isEnabled }
        set { undoButton.isEnabled = newValue }
    }

    override init(frame frameRect: NSRect) {
        colorWell = NSColorWell(style: .minimal)
        saveButton = NSButton(title: "Save", target: nil, action: nil)
        copyButton = NSButton(title: "Copy", target: nil, action: nil)
        undoButton = NSButton(title: "Undo", target: nil, action: nil)
        widthControl = NSSegmentedControl(labels: Self.widthPresets.map(\.title),
                                          trackingMode: .selectOne, target: nil, action: nil)
        statusLabel = NSTextField(labelWithString: "")
        super.init(frame: frameRect)
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: Self.height)
    }

    private func setUp() {
        NSColorPanel.shared.showsAlpha = false

        colorWell.color = RGBAColor.penRed.nsColor
        colorWell.target = self
        colorWell.action = #selector(colorChanged(_:))
        colorWell.toolTip = "Pen color"
        colorWell.refusesFirstResponder = true
        colorWell.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            colorWell.widthAnchor.constraint(equalToConstant: 44),
            colorWell.heightAnchor.constraint(equalToConstant: 24),
        ])

        configure(saveButton, action: #selector(saveClicked(_:)),
                  toolTip: "Save to screenshots folder (\u{2318}S)")
        configure(copyButton, action: #selector(copyClicked(_:)),
                  toolTip: "Copy image (\u{2318}C)")
        configure(undoButton, action: #selector(undoClicked(_:)),
                  toolTip: "Undo last stroke (\u{2318}Z)")
        undoButton.isEnabled = false

        widthControl.target = self
        widthControl.action = #selector(widthChanged(_:))
        widthControl.refusesFirstResponder = true
        widthControl.toolTip = "Pen width"
        widthControl.selectedSegment = Self.nearestPresetIndex(to: Preferences.penWidth)

        statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle
        statusLabel.alignment = .right
        statusLabel.cell?.truncatesLastVisibleLine = true
        statusLabel.setContentCompressionResistancePriority(.init(100), for: .horizontal)
        statusLabel.setContentHuggingPriority(.init(100), for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)

        let stack = NSStackView(views: [colorWell, saveButton, copyButton, undoButton,
                                        widthControl, spacer, statusLabel])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func configure(_ button: NSButton, action: Selector, toolTip: String) {
        button.target = self
        button.action = action
        button.bezelStyle = .rounded
        button.toolTip = toolTip
        button.refusesFirstResponder = true
        button.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    }

    private static func nearestPresetIndex(to width: CGFloat) -> Int {
        var best = 0
        var bestDistance = CGFloat.infinity
        for (i, preset) in widthPresets.enumerated() {
            let d = abs(preset.points - width)
            if d < bestDistance {
                bestDistance = d
                best = i
            }
        }
        return best
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    // MARK: - Public API

    /// Shows `text` and clears it after about three seconds, unless a newer
    /// status replaced it in the meantime.
    func showStatus(_ text: String) {
        statusGeneration &+= 1
        let generation = statusGeneration
        statusLabel.stringValue = text
        statusLabel.toolTip = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, self.statusGeneration == generation else { return }
            self.statusLabel.stringValue = ""
            self.statusLabel.toolTip = nil
        }
    }

    /// True while this toolbar's color well drives the shared color panel.
    var isColorWellActive: Bool { colorWell.isActive }

    func deactivateColorWell() {
        if colorWell.isActive {
            colorWell.deactivate()
        }
    }

    // MARK: - Actions

    @objc private func colorChanged(_ sender: NSColorWell) {
        onColorChange?(RGBAColor(nsColor: sender.color))
    }

    @objc private func widthChanged(_ sender: NSSegmentedControl) {
        let index = sender.selectedSegment
        guard Self.widthPresets.indices.contains(index) else { return }
        onWidthChange?(Self.widthPresets[index].points)
    }

    @objc private func saveClicked(_ sender: Any?) { onSave?() }
    @objc private func copyClicked(_ sender: Any?) { onCopy?() }
    @objc private func undoClicked(_ sender: Any?) { onUndo?() }
}
