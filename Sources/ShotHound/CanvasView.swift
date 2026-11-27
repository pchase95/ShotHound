import AppKit

/// The drawing surface of the markup window.
///
/// Freehand ink only: every mouse-down starts a brand-new stroke. There is no
/// selection, no hit testing of existing strokes and no way to move ink. The
/// stroke list is append-only apart from undo (pop) and redo (re-push).
///
/// Strokes are stored in IMAGE PIXEL coordinates with a bottom-left origin, the
/// same space as the export bitmap, so this view is deliberately NOT flipped.
@MainActor
final class CanvasView: NSView {
    let image: CapturedImage
    private(set) var strokes: [Stroke] = []
    private var redoStack: [Stroke] = []
    private var current: Stroke?

    var penColor: RGBAColor = .penRed
    var penWidthPoints: CGFloat = Preferences.penWidth
    /// Called whenever the undo/redo state changes.
    var onChange: (() -> Void)?

    private let backgroundColor = NSColor(white: 0.16, alpha: 1)

    init(image: CapturedImage) {
        self.image = image
        super.init(frame: NSRect(origin: .zero, size: image.pointSize))
        // Since the macOS 14 SDK, views do not clip drawing to their bounds by default
        // and `dirtyRect` may extend past them. Without this the canvas background
        // fill painted over the toolbar above it, hiding every toolbar control (v1 bug).
        clipsToBounds = true
    }

    /// Receives the context menu actions (the editor window controller).
    weak var commandTarget: AnyObject?

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - View configuration

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var isOpaque: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    // MARK: - Geometry

    /// The image aspect-fitted into the bounds (never upscaled), centered,
    /// origin rounded to whole points.
    var imageRect: CGRect {
        let pointSize = image.pointSize
        guard pointSize.width > 0, pointSize.height > 0,
              bounds.width > 0, bounds.height > 0 else {
            return CGRect(origin: .zero, size: pointSize)
        }
        var fit = min(bounds.width / pointSize.width, bounds.height / pointSize.height)
        fit = min(fit, 1)
        let size = CGSize(width: pointSize.width * fit, height: pointSize.height * fit)
        let origin = CGPoint(x: ((bounds.width - size.width) / 2).rounded(),
                             y: ((bounds.height - size.height) / 2).rounded())
        return CGRect(origin: origin, size: size)
    }

    /// Image pixels per view point at the current fit.
    var pixelsPerViewPoint: CGFloat {
        let width = imageRect.width
        guard width > 0 else { return max(1, image.scale) }
        return image.pixelSize.width / width
    }

    private func pixelPoint(fromView p: CGPoint) -> CGPoint {
        let rect = imageRect
        let ppv = pixelsPerViewPoint
        return CGPoint(x: (p.x - rect.minX) * ppv, y: (p.y - rect.minY) * ppv)
    }

    private func viewPoint(fromPixel p: CGPoint) -> CGPoint {
        let rect = imageRect
        let ppv = pixelsPerViewPoint
        return CGPoint(x: p.x / ppv + rect.minX, y: p.y / ppv + rect.minY)
    }

    private func pointInView(for event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        backgroundColor.setFill()
        dirtyRect.intersection(bounds).fill()

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let rect = imageRect
        guard rect.width > 0, rect.height > 0 else { return }

        ctx.interpolationQuality = .high
        ctx.draw(image.cgImage, in: rect)

        let ppv = pixelsPerViewPoint
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: 1 / ppv, y: 1 / ppv)
        AnnotationRenderer.draw(strokes + (current.map { [$0] } ?? []), in: ctx)
        ctx.restoreGState()

        // Hairline border so the image edge is visible against the dark background.
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.18).cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(rect.insetBy(dx: -0.5, dy: -0.5))
        ctx.restoreGState()
    }

    // MARK: - Mouse handling (freehand ink only)

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        // Control-click is a secondary click: show the context menu, never ink.
        if event.modifierFlags.contains(.control) {
            if let menu = menu(for: event) {
                NSMenu.popUpContextMenu(menu, with: event, for: self)
            }
            return
        }
        // Always a brand-new stroke. Existing ink is never hit-tested or grabbed.
        let p = pixelPoint(fromView: pointInView(for: event))
        current = Stroke(points: [p], color: penColor, lineWidth: penWidthPoints * pixelsPerViewPoint)
        redoStack.removeAll()
        invalidateCurrentTail()
        onChange?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard var stroke = current else { return }
        let p = pixelPoint(fromView: pointInView(for: event))
        if let last = stroke.points.last, hypot(p.x - last.x, p.y - last.y) < 0.5 {
            return
        }
        stroke.points.append(p)
        current = stroke
        invalidateCurrentTail()
    }

    override func mouseUp(with event: NSEvent) {
        guard var stroke = current else { return }
        let p = pixelPoint(fromView: pointInView(for: event))
        if let last = stroke.points.last, hypot(p.x - last.x, p.y - last.y) >= 0.5 {
            stroke.points.append(p)
        }
        strokes.append(stroke)
        current = nil
        needsDisplay = true
        onChange?()
    }

    // MARK: - Context menu (right-click / control-click; never draws)

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        commitCurrentStroke()
        guard let menu = menu(for: event) else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func rightMouseDragged(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {}

    /// A context menu's modal tracking swallows the left mouse-up of a stroke in
    /// progress, so finish that stroke before showing the menu.
    private func commitCurrentStroke() {
        guard let stroke = current else { return }
        strokes.append(stroke)
        current = nil
        needsDisplay = true
        onChange?()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        commitCurrentStroke()
        let menu = NSMenu(title: "ShotHound")
        func add(_ title: String, _ symbol: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = commandTarget
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        add("Copy Image", "doc.on.doc", #selector(EditorWindowController.copy(_:)))
        add("Save", "square.and.arrow.down", #selector(EditorWindowController.saveDocument(_:)))
        menu.addItem(.separator())
        add("Undo", "arrow.uturn.backward", #selector(EditorWindowController.undoStroke(_:)))
        add("Redo", "arrow.uturn.forward", #selector(EditorWindowController.redoStroke(_:)))
        menu.addItem(.separator())
        add("Close Window", "xmark", #selector(EditorWindowController.closeEditorWindow(_:)))
        return menu
    }

    /// Redraws only the area around the newest segment of the in-progress stroke.
    private func invalidateCurrentTail() {
        guard let stroke = current, !stroke.points.isEmpty else {
            needsDisplay = true
            return
        }
        let tail = stroke.points.suffix(3).map { viewPoint(fromPixel: $0) }
        var minX = CGFloat.infinity, minY = CGFloat.infinity
        var maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        for v in tail {
            minX = min(minX, v.x); minY = min(minY, v.y)
            maxX = max(maxX, v.x); maxY = max(maxY, v.y)
        }
        let widthInView = stroke.lineWidth / max(pixelsPerViewPoint, 0.0001)
        let pad = max(widthInView, penWidthPoints) + 4
        let dirty = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            .insetBy(dx: -pad, dy: -pad)
        setNeedsDisplay(dirty.integral)
    }

    // MARK: - Undo / redo / export

    var canUndo: Bool { current != nil || !strokes.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    func undoLast() {
        if current != nil {
            current = nil
        } else if let last = strokes.popLast() {
            redoStack.append(last)
        } else {
            NSSound.beep()
            return
        }
        needsDisplay = true
        onChange?()
    }

    func redoLast() {
        guard current == nil, let stroke = redoStack.popLast() else {
            NSSound.beep()
            return
        }
        strokes.append(stroke)
        needsDisplay = true
        onChange?()
    }

    /// Image plus all committed strokes at full pixel resolution.
    func flattened() -> CGImage? {
        AnnotationRenderer.flatten(image: image, strokes: strokes)
    }
}
