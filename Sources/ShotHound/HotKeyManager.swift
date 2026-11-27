import AppKit
import Carbon.HIToolbox

struct HotKeyDefinition: Sendable {
    let id: UInt32
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let displayName: String
}

/// Global hotkeys via Carbon RegisterEventHotKey (no Accessibility permission needed).
@MainActor final class HotKeyManager {
    static let shared = HotKeyManager()

    nonisolated static let defaultHotKeys: [HotKeyDefinition] = [
        HotKeyDefinition(id: 1,
                         keyCode: UInt32(kVK_ANSI_2),
                         carbonModifiers: UInt32(cmdKey | shiftKey),
                         displayName: "\u{2318}\u{21E7}2"),
        HotKeyDefinition(id: 2,
                         keyCode: UInt32(kVK_F13),
                         carbonModifiers: 0,
                         displayName: "F13"),
    ]

    private static let signature = OSType(0x50545348) // "PTSH"

    var onHotKey: (() -> Void)?
    private(set) var failedDisplayNames: [String] = []

    private var handlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []

    private init() {}

    func registerDefaults() {
        guard handlerRef == nil else { return }

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            let st = GetEventParameter(event,
                                       EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID),
                                       nil,
                                       MemoryLayout<EventHotKeyID>.size,
                                       nil,
                                       &hk)
            guard st == noErr else { return st }
            let id = hk.id
            Task { @MainActor in HotKeyManager.shared.fire(id) }
            return noErr
        }, 1, &spec, nil, &handlerRef)

        guard status == noErr else {
            NSLog("ShotHound: InstallEventHandler failed (%d)", Int(status))
            handlerRef = nil
            failedDisplayNames = Self.defaultHotKeys.map(\.displayName)
            return
        }

        failedDisplayNames = []
        for d in Self.defaultHotKeys {
            var ref: EventHotKeyRef?
            let st = RegisterEventHotKey(d.keyCode,
                                         d.carbonModifiers,
                                         EventHotKeyID(signature: Self.signature, id: d.id),
                                         GetApplicationEventTarget(),
                                         0,
                                         &ref)
            if st == noErr, let ref {
                hotKeyRefs.append(ref)
            } else {
                failedDisplayNames.append(d.displayName)
            }
        }
    }

    func fire(_ id: UInt32) {
        guard Self.defaultHotKeys.contains(where: { $0.id == id }) else { return }
        onHotKey?()
    }
}
