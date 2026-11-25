import AppKit
import CoreGraphics

@MainActor enum ScreenRecordingPermission {
    /// Returns true when the capture should go ahead.
    static func ensureAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        // Triggers the one-time system prompt and adds PeteShot to the list.
        if CGRequestScreenCaptureAccess() { return true }

        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "PeteShot needs Screen Recording permission"
        alert.informativeText = """
        To capture your screen, enable PeteShot in System Settings > Privacy & Security > Screen Recording, then quit and reopen PeteShot.

        After rebuilding or reinstalling PeteShot, you may need to toggle the permission off and on again.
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
