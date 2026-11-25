import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenuController: StatusMenuController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 1. Single-instance guard.
        let bundleID = Bundle.main.bundleIdentifier ?? "com.peteshot.app"
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != myPID }
        if !others.isEmpty {
            NSLog("PeteShot is already running (pid %d); exiting.", others[0].processIdentifier)
            NSApp.terminate(nil)
            return
        }

        // 2. Invisible main menu so key equivalents route through the responder chain.
        MainMenu.install(target: self)

        // 3. Menu bar status item.
        statusMenuController = StatusMenuController(target: self)

        // 4. Global hotkeys.
        HotKeyManager.shared.onHotKey = {
            CaptureController.shared.beginCapture()
        }
        HotKeyManager.shared.registerDefaults()
        let failed = HotKeyManager.shared.failedDisplayNames
        if !failed.isEmpty {
            NSLog("PeteShot: could not register hotkey(s): %@", failed.joined(separator: ", "))
            DispatchQueue.main.async {
                MainActor.assumeIsolated { Self.showHotKeyFailureAlert(failed) }
            }
        }

        // 5. Launch at login on first run.
        LoginItem.enableOnFirstLaunchIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    private static func showHotKeyFailureAlert(_ failed: [String]) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Some PeteShot shortcuts are unavailable"
        alert.informativeText = """
        macOS refused to register: \(failed.joined(separator: ", ")). Another app is probably \
        using it. You can still take screenshots with the other shortcut or from the PeteShot \
        menu bar icon.
        """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    // MARK: - Actions

    @objc func takeScreenshot(_ sender: Any?) {
        // Small delay so the status menu has closed and is not in the capture.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            CaptureController.shared.beginCapture()
        }
    }

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.show()
    }

    @objc func openScreenshotsFolder(_ sender: Any?) {
        let url = Preferences.saveFolder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
