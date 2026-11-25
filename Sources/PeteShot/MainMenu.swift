import AppKit

/// Installs an invisible main menu. An accessory app never shows it, but its key
/// equivalents still dispatch through the responder chain while the app is active
/// (e.g. when NSColorPanel is key and an editor window is only main).
@MainActor enum MainMenu {
    static func install(target: AppDelegate) {
        let mainMenu = NSMenu(title: "MainMenu")

        // App menu
        let appItem = NSMenuItem(title: "PeteShot", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "PeteShot")
        appMenu.addItem(withTitle: "About PeteShot",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings\u{2026}",
                                  action: #selector(AppDelegate.showSettings(_:)),
                                  keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        // No Cmd+Q here: quitting the menu bar agent would disable the global
        // hotkeys. Quit stays available from the status item menu.
        appMenu.addItem(withTitle: "Quit PeteShot",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // File menu
        let fileItem = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        let fileMenu = NSMenu(title: "File")
        let take = NSMenuItem(title: "Take Screenshot",
                              action: #selector(AppDelegate.takeScreenshot(_:)),
                              keyEquivalent: "")
        take.target = target
        fileMenu.addItem(take)
        fileMenu.addItem(.separator())
        fileMenu.addItem(nilTargetItem("Save", #selector(EditorWindowController.saveDocument(_:)), "s"))
        fileMenu.addItem(nilTargetItem("Close Window", #selector(NSWindow.performClose(_:)), "w"))
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        // Edit menu
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(nilTargetItem("Undo", #selector(EditorWindowController.undoStroke(_:)), "z"))
        editMenu.addItem(nilTargetItem("Redo", #selector(EditorWindowController.redoStroke(_:)), "z",
                                       modifiers: [.command, .shift]))
        editMenu.addItem(.separator())
        editMenu.addItem(nilTargetItem("Cut", #selector(NSText.cut(_:)), "x"))
        editMenu.addItem(nilTargetItem("Copy", #selector(EditorWindowController.copy(_:)), "c"))
        editMenu.addItem(nilTargetItem("Paste", #selector(NSText.paste(_:)), "v"))
        editMenu.addItem(nilTargetItem("Select All", #selector(NSText.selectAll(_:)), "a"))
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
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
