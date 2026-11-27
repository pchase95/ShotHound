import AppKit

/// Window subclass that handles the editor's key equivalents directly, so they
/// work no matter which view is first responder and never double-fire with the
/// main menu (AppKit asks the key window before the menu).
private final class EditorWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        guard let c = windowController as? EditorWindowController else {
            return super.performKeyEquivalent(with: event)
        }
        if mods == [.command] {
            switch key {
            case "s": c.saveDocument(nil); return true
            case "c": c.copy(nil); return true
            case "z": c.undo(nil); return true
            case "w": performClose(nil); return true
            // Cmd+Q in a markup window closes just that window; quitting the
            // menu bar agent would also disable the global hotkeys.
            case "q": performClose(nil); return true
            default: break
            }
        } else if mods == [.command, .shift], key == "z" {
            c.redo(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            close()
            return
        }
        super.keyDown(with: event)
    }
}

/// The markup window: toolbar on top, freehand canvas below.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private static var controllers: [EditorWindowController] = []

    static var openCount: Int { controllers.count }

    private let image: CapturedImage
    private let canvas: CanvasView
    private let toolbar: EditorToolbarView
    private let targetScreen: NSScreen?
    private var savedURL: URL?

    private static let toolbarHeight: CGFloat = EditorToolbarView.height
    private static let titleBarAllowance: CGFloat = 28
    private static let minContentWidth: CGFloat = 680
    private static let minCanvasHeight: CGFloat = 120

    @discardableResult
    static func open(with image: CapturedImage) -> EditorWindowController {
        let controller = EditorWindowController(image: image)
        controllers.append(controller)
        controller.present()
        return controller
    }

    private init(image: CapturedImage) {
        self.image = image
        self.canvas = CanvasView(image: image)
        self.toolbar = EditorToolbarView(frame: .zero)

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        self.targetScreen = screen

        // Size the canvas: actual point size, shrunk to fit 90% of the visible frame.
        let pointSize = image.pointSize
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let maxCanvas = CGSize(width: vis.width * 0.9,
                               height: vis.height * 0.9 - Self.toolbarHeight - Self.titleBarAllowance)
        var zoom: CGFloat = 1
        if pointSize.width > 0, pointSize.height > 0, maxCanvas.width > 0, maxCanvas.height > 0 {
            zoom = min(1, maxCanvas.width / pointSize.width, maxCanvas.height / pointSize.height)
        }
        let canvasSize = CGSize(width: (pointSize.width * zoom).rounded(.up),
                                height: (pointSize.height * zoom).rounded(.up))
        let contentSize = NSSize(width: max(canvasSize.width, Self.minContentWidth),
                                 height: max(canvasSize.height, Self.minCanvasHeight) + Self.toolbarHeight)

        let window = EditorWindow(contentRect: NSRect(origin: .zero, size: contentSize),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered,
                                  defer: false)
        window.title = "ShotHound"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: Self.minContentWidth,
                                       height: Self.minCanvasHeight + Self.toolbarHeight)
        window.tabbingMode = .disallowed
        window.collectionBehavior.formUnion([.moveToActiveSpace, .fullScreenAuxiliary])

        let container = NSView(frame: NSRect(origin: .zero, size: contentSize))
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        canvas.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(toolbar)
        container.addSubview(canvas)
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: container.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: Self.toolbarHeight),
            canvas.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        window.contentView = container
        window.initialFirstResponder = canvas

        super.init(window: window)
        window.delegate = self

        toolbar.onColorChange = { [weak self] color in
            self?.canvas.penColor = color
        }
        toolbar.onWidthChange = { [weak self] width in
            self?.canvas.penWidthPoints = width
            Preferences.penWidth = width
        }
        toolbar.onSave = { [weak self] in self?.saveDocument(nil) }
        toolbar.onCopy = { [weak self] in self?.copy(nil) }
        toolbar.onUndo = { [weak self] in self?.undo(nil) }
        canvas.onChange = { [weak self] in
            guard let self else { return }
            self.toolbar.undoEnabled = self.canvas.canUndo
        }
        toolbar.undoEnabled = canvas.canUndo
        canvas.commandTarget = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - Presentation

    private func present() {
        guard let window else { return }
        NSColorPanel.shared.showsAlpha = false

        if let screen = targetScreen ?? NSScreen.main {
            let vis = screen.visibleFrame
            var frame = window.frame
            frame.origin.x = (vis.midX - frame.width / 2).rounded()
            frame.origin.y = (vis.midY - frame.height / 2).rounded()
            let offset = CGFloat(24 * max(0, Self.openCount - 1))
            frame.origin.x += offset
            frame.origin.y -= offset
            // Clamp on-screen.
            frame.origin.x = min(max(frame.origin.x, vis.minX), max(vis.minX, vis.maxX - frame.width))
            frame.origin.y = min(max(frame.origin.y, vis.minY), max(vis.minY, vis.maxY - frame.height))
            window.setFrame(frame, display: false)
        } else {
            window.center()
        }

        // Become a regular app while editors are open so the focused editor owns
        // the menu bar.
        AppPresence.windowWillShow(window)

        // ShotHound is an accessory (LSUIElement) app triggered by a global hotkey.
        // On macOS 14+ activation is cooperative and may be refused right after the
        // screencapture process gave focus back to the previous app, so verify on
        // the next run-loop turn and retry.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        window.makeFirstResponder(canvas)
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.ensureFocused(retriesLeft: 3) }
        }
    }

    private func ensureFocused(retriesLeft: Int) {
        guard let window, window.isVisible else { return }
        if NSApp.isActive && window.isKeyWindow { return }
        NSRunningApplication.current.activate(options: [.activateAllWindows])
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
        guard retriesLeft > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            MainActor.assumeIsolated { self?.ensureFocused(retriesLeft: retriesLeft - 1) }
        }
    }

    // MARK: - Actions (also reached through the responder chain from the main menu)

    @objc func saveDocument(_ sender: Any?) {
        guard let flattened = canvas.flattened() else {
            NSSound.beep()
            toolbar.showStatus("Could not render image")
            return
        }
        do {
            let folder = Preferences.saveFolder.standardizedFileURL
            // Re-saving this capture overwrites its own file; a new name never
            // overwrites a file this window did not write (same-second captures).
            let target: URL
            if let previous = savedURL, previous.deletingLastPathComponent().standardizedFileURL == folder {
                target = previous
            } else {
                target = ImageExporter.uniqueURL(in: folder, for: image.capturedAt)
            }
            let url = try ImageExporter.save(flattened, scale: image.scale, to: target)
            savedURL = url
            let shown = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
            toolbar.showStatus("Saved to " + shown)
        } catch {
            NSSound.beep()
            toolbar.showStatus("Save failed")
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Could not save screenshot"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "OK")
            if let window {
                alert.beginSheetModal(for: window, completionHandler: nil)
            } else {
                alert.runModal()
            }
        }
    }

    @objc func copy(_ sender: Any?) {
        guard let flattened = canvas.flattened(),
              ImageExporter.copyToPasteboard(flattened, scale: image.scale) else {
            NSSound.beep()
            toolbar.showStatus("Could not copy image")
            return
        }
        toolbar.showStatus("Copied to clipboard")
    }

    @objc func undo(_ sender: Any?) {
        canvas.undoLast()
    }

    @objc func redo(_ sender: Any?) {
        canvas.redoLast()
    }

    /// Menu-routed variants. NSWindow itself implements `undo:`/`redo:` (forwarding
    /// to its empty NSUndoManager), so a nil-targeted `undo:` from the main menu
    /// would be swallowed by the color panel or the window before reaching here.
    @objc func undoStroke(_ sender: Any?) { undo(sender) }
    @objc func redoStroke(_ sender: Any?) { redo(sender) }

    @objc func closeEditorWindow(_ sender: Any?) { window?.performClose(sender) }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undoStroke(_:)), #selector(undo(_:)):
            return canvas.canUndo
        case #selector(redoStroke(_:)), #selector(redo(_:)):
            return canvas.canRedo
        default:
            return true
        }
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        let wasDrivingColorPanel = toolbar.isColorWellActive
        toolbar.deactivateColorWell()
        let othersOpen = Self.controllers.contains { $0 !== self }
        if NSColorPanel.shared.isVisible, wasDrivingColorPanel || !othersOpen {
            NSColorPanel.shared.orderOut(nil)
        }
        if let window { AppPresence.windowWillClose(window) }
        // Defer the release so the window is not deallocated while AppKit is
        // still unwinding the event (Escape / Cmd+W) that closed it.
        Task { @MainActor in
            Self.controllers.removeAll { $0 === self }
        }
    }
}
