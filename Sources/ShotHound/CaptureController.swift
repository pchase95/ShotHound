import AppKit

@MainActor final class CaptureController {
    static let shared = CaptureController()

    private(set) var isCapturing: Bool = false

    private init() {}

    func beginCapture() {
        guard !isCapturing else { return }
        // Set before the permission check: its alert runs modally, and a hotkey
        // pressed meanwhile must not re-enter and stack a second alert.
        isCapturing = true
        guard ScreenRecordingPermission.ensureAccess() else {
            isCapturing = false
            return
        }

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        let fallbackScale = max(1, screen?.backingScaleFactor ?? 2)

        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShotHound-\(UUID().uuidString).png")

        Task {
            _ = await Self.runScreencapture(to: tmp)
            self.finish(tmp, fallbackScale)
        }
    }

    private func finish(_ tmp: URL, _ fallbackScale: CGFloat) {
        isCapturing = false
        defer { try? FileManager.default.removeItem(at: tmp) }

        let fm = FileManager.default
        guard fm.fileExists(atPath: tmp.path),
              let attrs = try? fm.attributesOfItem(atPath: tmp.path),
              let size = attrs[.size] as? NSNumber, size.int64Value > 0 else {
            // User pressed Escape: nothing captured.
            return
        }

        guard let image = CapturedImage.load(contentsOf: tmp, fallbackScale: fallbackScale) else {
            NSSound.beep()
            return
        }

        EditorWindowController.open(with: image)
    }

    /// Runs /usr/sbin/screencapture without blocking the main thread.
    private nonisolated static func runScreencapture(to url: URL) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            // -i interactive drag selection, -x no sound, -o no window shadow.
            process.arguments = ["-i", "-x", "-o", "-t", "png", url.path]
            process.terminationHandler = { p in
                cont.resume(returning: p.terminationStatus == 0)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                NSLog("ShotHound: failed to launch screencapture: %@", error.localizedDescription)
                cont.resume(returning: false)
            }
        }
    }
}
