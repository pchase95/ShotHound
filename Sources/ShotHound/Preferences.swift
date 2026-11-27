import Foundation
import CoreGraphics

/// UserDefaults-backed settings. Nothing is cached: every read goes to
/// `UserDefaults.standard`, so changes take effect on the very next use.
enum Preferences {
    private enum Key {
        static let saveFolderPath = "saveFolderPath"
        static let penWidth = "penWidth"
        static let hasConfiguredLoginItem = "hasConfiguredLoginItem"
        static let didMigrateLegacySettings = "didMigrateLegacySettings"
    }

    /// Defaults domain of the app's previous name (PeteShot).
    private static let legacyDomain = "com.peteshot.app"

    private static let defaultPenWidth: CGFloat = 4
    private static let penWidthRange: ClosedRange<CGFloat> = 1...30

    private static var defaults: UserDefaults { UserDefaults.standard }

    /// ~/Pictures/Screenshots
    static let defaultSaveFolder: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Pictures/Screenshots", isDirectory: true)

    /// Folder that Save writes into. Falls back to `defaultSaveFolder`.
    /// The folder is created by the exporter at save time, not here.
    static var saveFolder: URL {
        get {
            if let path = defaults.string(forKey: Key.saveFolderPath),
               !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let expanded = (path as NSString).expandingTildeInPath
                return URL(fileURLWithPath: expanded, isDirectory: true)
            }
            return defaultSaveFolder
        }
        set {
            defaults.set(newValue.standardizedFileURL.path, forKey: Key.saveFolderPath)
        }
    }

    static func resetSaveFolder() {
        defaults.removeObject(forKey: Key.saveFolderPath)
    }

    /// Pen width in screen points. Default 4, clamped to 1...30.
    static var penWidth: CGFloat {
        get {
            guard defaults.object(forKey: Key.penWidth) != nil else { return defaultPenWidth }
            let stored = CGFloat(defaults.double(forKey: Key.penWidth))
            guard stored.isFinite, stored > 0 else { return defaultPenWidth }
            return clampPenWidth(stored)
        }
        set {
            let value = newValue.isFinite && newValue > 0 ? clampPenWidth(newValue) : defaultPenWidth
            defaults.set(Double(value), forKey: Key.penWidth)
        }
    }

    static var hasConfiguredLoginItem: Bool {
        get { defaults.bool(forKey: Key.hasConfiguredLoginItem) }
        set { defaults.set(newValue, forKey: Key.hasConfiguredLoginItem) }
    }

    /// One-time copy of the save folder and pen width from the PeteShot settings, so the
    /// rename keeps the user's choices. Login item and permission state are not copied:
    /// ShotHound is a new app to macOS and registers and asks for those itself.
    static func migrateLegacySettingsIfNeeded() {
        guard !defaults.bool(forKey: Key.didMigrateLegacySettings) else { return }
        defer { defaults.set(true, forKey: Key.didMigrateLegacySettings) }
        guard let legacy = defaults.persistentDomain(forName: legacyDomain) else { return }
        for key in [Key.saveFolderPath, Key.penWidth] where defaults.object(forKey: key) == nil {
            if let value = legacy[key] {
                defaults.set(value, forKey: key)
            }
        }
    }

    private static func clampPenWidth(_ value: CGFloat) -> CGFloat {
        min(max(value, penWidthRange.lowerBound), penWidthRange.upperBound)
    }
}
