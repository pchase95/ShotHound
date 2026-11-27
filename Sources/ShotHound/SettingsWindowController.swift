import AppKit

/// Settings window: save folder, launch at login, and the shortcut list.
@MainActor final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private let pathLabel = NSTextField(labelWithString: "")
    private var loginCheckbox: NSButton!
    private var hasBeenShown = false

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 250),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "ShotHound Settings"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        buildContent(in: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        guard let window else { return }
        refresh()
        if !window.isVisible || !hasBeenShown {
            window.center()
            hasBeenShown = true
        }
        AppPresence.windowWillShow(window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window { AppPresence.windowWillClose(window) }
    }

    // MARK: - Layout

    private func buildContent(in window: NSWindow) {
        // Save location section
        let saveHeader = sectionHeader("Save screenshots to:")

        pathLabel.isEditable = false
        pathLabel.isSelectable = true
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.usesSingleLineMode = true
        pathLabel.maximumNumberOfLines = 1
        pathLabel.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        pathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pathLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let folderIcon = NSImageView()
        if let image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Folder") {
            folderIcon.image = image
        }
        folderIcon.contentTintColor = .secondaryLabelColor
        folderIcon.setContentHuggingPriority(.required, for: .horizontal)

        let pathRow = NSStackView(views: [folderIcon, pathLabel])
        pathRow.orientation = .horizontal
        pathRow.spacing = 6
        pathRow.alignment = .centerY
        pathRow.distribution = .fill

        let chooseButton = NSButton(title: "Choose\u{2026}", target: self, action: #selector(chooseFolder(_:)))
        let resetButton = NSButton(title: "Reset to Default", target: self, action: #selector(resetFolder(_:)))
        let revealButton = NSButton(title: "Show in Finder", target: self, action: #selector(showInFinder(_:)))
        let buttonRow = NSStackView(views: [chooseButton, resetButton, revealButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 8

        // Launch at login
        let checkbox = NSButton(checkboxWithTitle: "Launch ShotHound at login",
                                target: self,
                                action: #selector(toggleLaunchAtLogin(_:)))
        loginCheckbox = checkbox

        // Shortcuts section
        let shortcutsHeader = sectionHeader("Shortcuts")
        let failed = Set(HotKeyManager.shared.failedDisplayNames)
        let takeNames = HotKeyManager.defaultHotKeys
            .map { failed.contains($0.displayName) ? "\($0.displayName) (unavailable, in use elsewhere)" : $0.displayName }
            .joined(separator: "  or  ")
        let takeLabel = NSTextField(labelWithString: "Take screenshot:  " + takeNames)
        let editorLabel = NSTextField(labelWithString:
            "In the editor:  \u{2318}S save   \u{2318}C copy   \u{2318}Z undo   Esc close")
        editorLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        editorLabel.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [
            saveHeader, pathRow, buttonRow,
            separator(),
            checkbox,
            separator(),
            shortcutsHeader, takeLabel, editorLabel,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.setCustomSpacing(4, after: saveHeader)
        stack.setCustomSpacing(4, after: shortcutsHeader)
        stack.setCustomSpacing(2, after: takeLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 250))
        content.translatesAutoresizingMaskIntoConstraints = true
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 480),
            pathRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
        ])
        for view in stack.arrangedSubviews where view is NSBox {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40).isActive = true
        }
        window.contentView = content
        let fitting = content.fittingSize
        window.setContentSize(NSSize(width: 480, height: max(200, fitting.height)))
        refresh()
    }

    private func sectionHeader(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        return label
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    private func refresh() {
        let folder = Preferences.saveFolder
        pathLabel.stringValue = (folder.path as NSString).abbreviatingWithTildeInPath
        pathLabel.toolTip = folder.path
        loginCheckbox?.state = LoginItem.isEnabled ? .on : .off
    }

    // MARK: - Actions

    @objc private func chooseFolder(_ sender: Any?) {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder where ShotHound saves screenshots."
        let current = Preferences.saveFolder
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: current.path, isDirectory: &isDir), isDir.boolValue {
            panel.directoryURL = current
        } else {
            panel.directoryURL = current.deletingLastPathComponent()
        }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated {
                Preferences.saveFolder = url
                self?.refresh()
            }
        }
    }

    @objc private func resetFolder(_ sender: Any?) {
        Preferences.resetSaveFolder()
        refresh()
    }

    @objc private func showInFinder(_ sender: Any?) {
        let folder = Preferences.saveFolder
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            presentError(message: "Could not create the folder.", info: error.localizedDescription)
            return
        }
        NSWorkspace.shared.open(folder)
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        let on = sender.state == .on
        do {
            try LoginItem.setEnabled(on)
            Preferences.hasConfiguredLoginItem = true
        } catch {
            sender.state = on ? .off : .on
            presentError(
                message: on ? "Could not enable launch at login." : "Could not disable launch at login.",
                info: error.localizedDescription
                    + "\n\nYou can also manage this in System Settings > General > Login Items."
            )
        }
        sender.state = LoginItem.isEnabled ? .on : .off
    }

    private func presentError(message: String, info: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = info
        alert.addButton(withTitle: "OK")
        if let window, window.isVisible {
            alert.beginSheetModal(for: window, completionHandler: nil)
        } else {
            alert.runModal()
        }
    }
}
