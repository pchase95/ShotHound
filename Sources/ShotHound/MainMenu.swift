import AppKit

/// The app's main menu. It is shown in the macOS menu bar whenever a ShotHound
/// window is focused (see `AppPresence`, which makes the app `.regular` while its
/// windows are open). Its key equivalents also route through the responder chain
/// when, for example, the color panel is key and an editor window is only main.
///
/// Editor items are nil-targeted, so AppKit enables them only when an editor is
/// in the responder chain (and `EditorWindowController.validateMenuItem` refines
/// Undo/Redo).
@MainActor enum MainMenu {
    static func install(target: AppDelegate?) {
        let mainMenu = NSMenu(title: "MainMenu")

        // ShotHound (application) menu
        let appMenu = submenu("ShotHound", in: mainMenu)
        appMenu.addItem(withTitle: "About ShotHound",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings\u{2026}",
                                  action: #selector(AppDelegate.showSettings(_:)),
                                  keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide ShotHound",
                        action: #selector(NSApplication.hide(_:)),
                        keyEquivalent: "h")
        appMenu.addItem(.separator())
        // Deliberately no Cmd+Q: quitting the menu bar agent would disable the
        // global hotkeys. Cmd+Q in an editor closes just that window.
        appMenu.addItem(withTitle: "Quit ShotHound",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "")

        // File menu
        let fileMenu = submenu("File", in: mainMenu)
        let take = NSMenuItem(title: "Take Screenshot",
                              action: #selector(AppDelegate.takeScreenshot(_:)),
                              keyEquivalent: "")
        take.target = target
        fileMenu.addItem(take)
        let folder = NSMenuItem(title: "Open Screenshots Folder",
                                action: #selector(AppDelegate.openScreenshotsFolder(_:)),
                                keyEquivalent: "")
        folder.target = target
        fileMenu.addItem(folder)
        fileMenu.addItem(.separator())
        fileMenu.addItem(nilTargetItem("Save", #selector(EditorWindowController.saveDocument(_:)), "s"))
        fileMenu.addItem(nilTargetItem("Copy Image", #selector(EditorWindowController.copy(_:)), "c",
                                       modifiers: [.command, .shift]))
        fileMenu.addItem(.separator())
        fileMenu.addItem(nilTargetItem("Close Window", #selector(NSWindow.performClose(_:)), "w"))

        // Edit menu
        let editMenu = submenu("Edit", in: mainMenu)
        editMenu.addItem(nilTargetItem("Undo", #selector(EditorWindowController.undoStroke(_:)), "z"))
        editMenu.addItem(nilTargetItem("Redo", #selector(EditorWindowController.redoStroke(_:)), "z",
                                       modifiers: [.command, .shift]))
        editMenu.addItem(.separator())
        // Cut/Paste/Select All serve text fields such as the color panel's Hex
        // field; they auto-disable when an editor canvas is first responder.
        editMenu.addItem(nilTargetItem("Cut", #selector(NSText.cut(_:)), "x"))
        editMenu.addItem(nilTargetItem("Copy", #selector(EditorWindowController.copy(_:)), "c"))
        editMenu.addItem(nilTargetItem("Paste", #selector(NSText.paste(_:)), "v"))
        editMenu.addItem(nilTargetItem("Select All", #selector(NSText.selectAll(_:)), "a"))

        // Window menu
        let windowMenu = submenu("Window", in: mainMenu)
        windowMenu.addItem(nilTargetItem("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
        windowMenu.addItem(nilTargetItem("Zoom", #selector(NSWindow.performZoom(_:)), ""))
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front",
                           action: #selector(NSApplication.arrangeInFront(_:)),
                           keyEquivalent: "")

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    private static func submenu(_ title: String, in mainMenu: NSMenu) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        item.submenu = menu
        mainMenu.addItem(item)
        return menu
    }

    private static func nilTargetItem(_ title: String,
                                      _ action: Selector,
                                      _ key: String,
                                      modifiers: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = nil
        return item
    }
}
