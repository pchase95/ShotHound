import Foundation
import ServiceManagement

/// Launch-at-login management. Prefers `SMAppService.mainApp`; falls back to a
/// per-user LaunchAgent plist if registration fails (e.g. ad-hoc signing quirks).
@MainActor enum LoginItem {
    private static let agentLabel = "com.peteshot.app"

    private static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(agentLabel).plist", isDirectory: false)
    }

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
            || FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try enable()
        } else {
            try disable()
        }
    }

    /// Turns launch-at-login on the first time the INSTALLED app runs.
    /// A dev build (not in /Applications) never registers itself and does not
    /// set the flag, so the installed copy still gets its first-launch default.
    static func enableOnFirstLaunchIfNeeded() {
        guard !Preferences.hasConfiguredLoginItem else { return }
        guard Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        do {
            try setEnabled(true)
        } catch {
            NSLog("PeteShot: could not enable launch at login: \(error.localizedDescription)")
        }
        Preferences.hasConfiguredLoginItem = true
    }

    // MARK: - Private

    private static func enable() throws {
        let service = SMAppService.mainApp
        if service.status == .enabled { return }
        do {
            try service.register()
        } catch let registerError {
            do {
                try writeLaunchAgent()
            } catch {
                // Report the original, more meaningful error.
                throw registerError
            }
        }
    }

    private static func disable() throws {
        let service = SMAppService.mainApp
        if service.status == .enabled {
            try? service.unregister()
        }
        let fm = FileManager.default
        let path = launchAgentURL.path
        if fm.fileExists(atPath: path) {
            try fm.removeItem(at: launchAgentURL)
        }
        if service.status == .enabled {
            throw LoginItemError.couldNotDisable
        }
    }

    private static func writeLaunchAgent() throws {
        let plist: [String: Any] = [
            "Label": agentLabel,
            "ProgramArguments": ["/usr/bin/open", "-g", "-a", Bundle.main.bundlePath],
            "RunAtLoad": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let dir = launchAgentURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: launchAgentURL, options: .atomic)
    }
}

private enum LoginItemError: LocalizedError {
    case couldNotDisable

    var errorDescription: String? {
        switch self {
        case .couldNotDisable:
            return "PeteShot could not be removed from your login items."
        }
    }
}
