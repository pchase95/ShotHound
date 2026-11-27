import AppKit

/// ShotHound is a menu bar agent (LSUIElement, `.accessory`). While any of its own
/// windows (markup editors, Settings) is open it becomes a regular app so that,
/// when focused, it owns the macOS menu bar (ShotHound / File / Edit / Window) and
/// shows a Dock icon. When the last such window closes it goes back to `.accessory`.
@MainActor enum AppPresence {
    private static var openWindows = Set<ObjectIdentifier>()

    /// Call right before showing a ShotHound window.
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
                // Untracked panels (the About panel) would otherwise be hidden with
                // the app and resurface unexpectedly on the next activation, with no
                // menu bar or Dock icon to reach them meanwhile; close them first.
                for window in NSApp.windows where window.isVisible && !(window is NSColorPanel)
                    && window.className.contains("About") {
                    window.orderOut(nil)
                }
                if NSApp.isActive {
                    NSApp.hide(nil)
                    // Hiding was only to give up activation; do not leave the app in
                    // the hidden state, or later-shown windows inherit it.
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
                        }
                    }
                }
            }
        }
    }

    static var hasOpenWindows: Bool { !openWindows.isEmpty }
}
