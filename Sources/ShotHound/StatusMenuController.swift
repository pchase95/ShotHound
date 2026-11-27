import AppKit

@MainActor final class StatusMenuController: NSObject {
    private let statusItem: NSStatusItem
    private weak var target: AppDelegate?

    init(target: AppDelegate) {
        self.target = target
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            if let image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "ShotHound") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "SH"
            }
            button.toolTip = "ShotHound"
        }

        statusItem.menu = buildMenu(target: target)
    }

    private func buildMenu(target: AppDelegate) -> NSMenu {
        let menu = NSMenu(title: "ShotHound")

        let take = NSMenuItem(title: "Take Screenshot",
                              action: #selector(AppDelegate.takeScreenshot(_:)),
                              keyEquivalent: "2")
        take.keyEquivalentModifierMask = [.command, .shift]
        take.target = target
        menu.addItem(take)

        let settings = NSMenuItem(title: "Settings\u{2026}",
                                  action: #selector(AppDelegate.showSettings(_:)),
                                  keyEquivalent: ",")
        settings.keyEquivalentModifierMask = [.command]
        settings.target = target
        menu.addItem(settings)

        let folder = NSMenuItem(title: "Open Screenshots Folder",
                                action: #selector(AppDelegate.openScreenshotsFolder(_:)),
                                keyEquivalent: "")
        folder.target = target
        menu.addItem(folder)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit ShotHound",
                              action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.keyEquivalentModifierMask = [.command]
        quit.target = NSApp
        menu.addItem(quit)

        return menu
    }
}
