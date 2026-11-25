import AppKit

/// PeteShot is a menu bar agent (LSUIElement, `.accessory`). While any of its own
/// windows (markup editors, Settings) is open it becomes a regular app so that,
/// when focused, it owns the macOS menu bar (PeteShot / File / Edit / Window) and
/// shows a Dock icon. When the last such window closes it goes back to `.accessory`.
@MainActor enum AppPresence {
    private static var openWindows = Set<ObjectIdentifier>()

    /// Call right before showing a PeteShot window.
    static func windowWillShow(_ window: NSWindow) {
        openWindows.insert(ObjectIdentifier(window))
        if NSApp.isHidden {
            NSApp.unhide(nil)
        }
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
    }

    /// Call from `windowWillClose(_:)`.
    static func windowWillClose(_ window: NSWindow) {
        guard openWindows.remove(ObjectIdentifier(window)) != nil else { return }
        guard openWindows.isEmpty else { return }
        // Defer past the close so AppKit finishes ordering the window out first.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard openWindows.isEmpty, NSApp.activationPolicy() != .accessory else { return }
                NSApp.setActivationPolicy(.accessory)
                // An accessory app that stays active would leave its menus in the
                // menu bar with nothing to act on; hand focus back to the next app.
                // Nothing is visible any more, so hiding only gives up activation.
                if NSApp.isActive {
                    NSApp.hide(nil)
                }
            }
        }
    }

    static var hasOpenWindows: Bool { !openWindows.isEmpty }
}
