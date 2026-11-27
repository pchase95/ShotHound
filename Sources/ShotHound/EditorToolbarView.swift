import AppKit

/// The strip above the canvas:
///   [preset color swatches] [color well: any color] [Save] | [Copy] [Undo] [pen width] ... status
/// Save sits immediately to the right of the color picker and saves straight to
/// the default screenshots folder.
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

    static let presetColors: [(name: String, color: RGBAColor)] = [
        ("Red", .penRed),
        ("Orange", RGBAColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1)),
        ("Yellow", RGBAColor(red: 1.0, green: 0.84, blue: 0.0, alpha: 1)),
        ("Green", RGBAColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1)),
        ("Blue", RGBAColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1)),
        ("Black", RGBAColor(red: 0, green: 0, blue: 0, alpha: 1)),
        ("White", RGBAColor(red: 1, green: 1, blue: 1, alpha: 1)),
    ]

    private var swatches: [ColorSwatchButton] = []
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
        colorWell = NSColorWell(style: .default)
        saveButton = NSButton(title: "Save", target: nil, action: nil)
        copyButton = NSButton(title: "", target: nil, action: nil)
        undoButton = NSButton(title: "", target: nil, action: nil)
        widthControl = NSSegmentedControl(images: Self.widthPresets.map { Self.lineImage(width: $0.points) },
                                          trackingMode: .selectOne, target: nil, action: nil)
        statusLabel = NSTextField(labelWithString: "")
        super.init(frame: frameRect)
        clipsToBounds = true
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

        // Preset swatches (red selected by default).
        for (index, preset) in Self.presetColors.enumerated() {
            let swatch = ColorSwatchButton(color: preset.color)
            swatch.toolTip = preset.name
            swatch.setAccessibilityLabel(preset.name + " pen")
            swatch.tag = index
            swatch.target = self
            swatch.action = #selector(swatchClicked(_:))
            swatches.append(swatch)
        }
        let swatchRow = NSStackView(views: swatches)
        swatchRow.orientation = .horizontal
        swatchRow.spacing = 2
        swatchRow.setHuggingPriority(.required, for: .horizontal)

        // Bordered well: shows the current pen color and opens the system color
        // panel for any other color.
        colorWell.color = RGBAColor.penRed.nsColor
        colorWell.target = self
        colorWell.action = #selector(colorChanged(_:))
        colorWell.toolTip = "More colors\u{2026}"
        colorWell.setAccessibilityLabel("More pen colors")
        colorWell.refusesFirstResponder = true
        colorWell.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            colorWell.widthAnchor.constraint(equalToConstant: 38),
            colorWell.heightAnchor.constraint(equalToConstant: 24),
        ])

        configure(saveButton, symbol: "square.and.arrow.down", action: #selector(saveClicked(_:)),
                  toolTip: "Save to screenshots folder (\u{2318}S)")
        saveButton.imagePosition = .imageLeading
        saveButton.bezelColor = .controlAccentColor
        saveButton.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        saveButton.setAccessibilityLabel("Save")

        configure(copyButton, symbol: "doc.on.doc", action: #selector(copyClicked(_:)),
                  toolTip: "Copy image (\u{2318}C)")
        copyButton.imagePosition = .imageOnly
        copyButton.setAccessibilityLabel("Copy image")

        configure(undoButton, symbol: "arrow.uturn.backward", action: #selector(undoClicked(_:)),
                  toolTip: "Undo last stroke (\u{2318}Z)")
        undoButton.imagePosition = .imageOnly
        undoButton.setAccessibilityLabel("Undo")
        undoButton.isEnabled = false

        widthControl.target = self
        widthControl.action = #selector(widthChanged(_:))
        widthControl.refusesFirstResponder = true
        widthControl.toolTip = "Pen width"
        for (i, preset) in Self.widthPresets.enumerated() {
            widthControl.setToolTip(preset.title + " pen", forSegment: i)
            widthControl.setWidth(28, forSegment: i)
        }
        widthControl.selectedSegment = Self.nearestPresetIndex(to: Preferences.penWidth)
        widthControl.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle
        statusLabel.alignment = .right
        statusLabel.cell?.truncatesLastVisibleLine = true
        statusLabel.setContentCompressionResistancePriority(.init(100), for: .horizontal)
        statusLabel.setContentHuggingPriority(.init(1), for: .horizontal)
        // Keep room for "Saved to ..." / "Copied to clipboard" feedback; the editor's
        // minimum content width (EditorWindowController.minContentWidth) leaves space.
        let statusMin = statusLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 160)
        statusMin.priority = .init(999)
        statusMin.isActive = true

        let stack = NSStackView(views: [swatchRow, colorWell, saveButton, copyButton, undoButton,
                                        widthControl, statusLabel])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.setCustomSpacing(6, after: swatchRow)
        stack.setCustomSpacing(12, after: saveButton)
        stack.setCustomSpacing(4, after: copyButton)
        stack.setCustomSpacing(12, after: undoButton)
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        updateSwatchSelection(for: .penRed)
    }

    private func configure(_ button: NSButton, symbol: String, action: Selector, toolTip: String) {
        button.target = self
        button.action = action
        button.bezelStyle = .rounded
        button.toolTip = toolTip
        button.refusesFirstResponder = true
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)
    }

    /// Template image of a horizontal line `width` points thick, for the pen width control.
    private static func lineImage(width: CGFloat) -> NSImage {
        let size = NSSize(width: 18, height: 12)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            let h = min(width, rect.height)
            NSBezierPath(roundedRect: NSRect(x: 1, y: (rect.height - h) / 2, width: rect.width - 2, height: h),
                         xRadius: h / 2, yRadius: h / 2).fill()
            return true
        }
        image.isTemplate = true
        return image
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

    private func updateSwatchSelection(for color: RGBAColor) {
        for swatch in swatches {
            swatch.isSelectedSwatch = Self.approximatelyEqual(swatch.color, color)
        }
    }

    private static func approximatelyEqual(_ a: RGBAColor, _ b: RGBAColor) -> Bool {
        abs(a.red - b.red) < 0.01 && abs(a.green - b.green) < 0.01 && abs(a.blue - b.blue) < 0.01
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.intersection(bounds).fill()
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

    @objc private func swatchClicked(_ sender: ColorSwatchButton) {
        let color = sender.color
        colorWell.color = color.nsColor  // does not send the well's action
        updateSwatchSelection(for: color)
        onColorChange?(color)
    }

    @objc private func colorChanged(_ sender: NSColorWell) {
        let color = RGBAColor(nsColor: sender.color)
        updateSwatchSelection(for: color)
        onColorChange?(color)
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

/// A round color chip with a ring around it when selected.
@MainActor
final class ColorSwatchButton: NSControl {
    let color: RGBAColor
    var isSelectedSwatch = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isSelectedSwatch ? "selected" : nil)
        }
    }

    private static let side: CGFloat = 22

    init(color: RGBAColor) {
        self.color = color
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        refusesFirstResponder = true
        setAccessibilityRole(.button)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.side),
            heightAnchor.constraint(equalToConstant: Self.side),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let outer = bounds.insetBy(dx: 1, dy: 1)
        if isSelectedSwatch {
            NSColor.controlAccentColor.setStroke()
            let ring = NSBezierPath(ovalIn: outer)
            ring.lineWidth = 2
            ring.stroke()
        }
        let chip = bounds.insetBy(dx: 4.5, dy: 4.5)
        color.nsColor.setFill()
        let path = NSBezierPath(ovalIn: chip)
        path.fill()
        // Hairline so black and white chips stay visible in both appearances.
        NSColor.labelColor.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        // Track until mouse-up inside, like a button.
        var inside = true
        while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            inside = bounds.contains(convert(next.locationInWindow, from: nil))
            if next.type == .leftMouseUp { break }
        }
        if inside {
            sendAction(action, to: target)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        sendAction(action, to: target)
        return true
    }
}
