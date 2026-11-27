import AppKit
import CoreGraphics

@MainActor enum ScreenRecordingPermission {
    private static let requestedKey = "didRequestScreenCapture"

    /// Returns true when the capture should go ahead.
    static func ensureAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        // First attempt: show only the system prompt (it adds ShotHound to the
        // Screen Recording list). CGRequestScreenCaptureAccess returns at once, so
        // showing our own alert now would stack two dialogs.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: requestedKey) {
            defaults.set(true, forKey: requestedKey)
            return CGRequestScreenCaptureAccess()
        }

        // Later attempts: nudge the system again (no-op if already asked) and explain.
        if CGRequestScreenCaptureAccess() { return true }

        NSApp.activate()

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "ShotHound needs Screen Recording permission"
        alert.informativeText = """
        To capture your screen, enable ShotHound in System Settings > Privacy & Security > Screen Recording, then quit and reopen ShotHound.

        After rebuilding or reinstalling ShotHound, you may need to toggle the permission off and on again.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Try Anyway")
        alert.addButton(withTitle: "Cancel")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
            return false
        case .alertSecondButtonReturn:
            // Preflight can be stale until relaunch; let the user try.
            return true
        default:
            return false
        }
    }
}
