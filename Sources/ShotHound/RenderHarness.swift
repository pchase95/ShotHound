import AppKit

/// Debug-only render harness: `ShotHound --render-editor <input.png> <output.png>`.
///
/// Runs a normal NSApplication (needs a window-server session) but skips everything
/// AppDelegate does: no single-instance guard, no hotkeys, no status item, no login
/// item. It opens an editor exactly as a real capture would, lets layout settle,
/// renders the whole window (title bar included) into a PNG and exits.
///
/// Safe to run next to an installed, running ShotHound.
@MainActor final class RenderHarnessDelegate: NSObject, NSApplicationDelegate {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--render-editor") else { return }
        guard args.count > i + 2 else {
            FileHandle.standardError.write(Data("usage: ShotHound --render-editor <input.png> <output.png>\n".utf8))
            exit(2)
        }
        let input = URL(fileURLWithPath: args[i + 1])
        let output = URL(fileURLWithPath: args[i + 2])
        let app = NSApplication.shared
        let delegate = RenderHarnessDelegate(input: input, output: output)
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        exit(0) // not reached; the delegate exits
    }

    private let input: URL
    private let output: URL

    private init(input: URL, output: URL) {
        self.input = input
        self.output = output
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install(target: nil)
        guard let image = CapturedImage.load(contentsOf: input, fallbackScale: 2) else {
            Self.fail("could not load \(input.path)")
        }
        let controller = EditorWindowController.open(with: image)
        Task { @MainActor in
            // A few run-loop turns for layout, activation-policy switch and drawing.
            for _ in 0..<6 {
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
            guard let window = controller.window else { Self.fail("no window") }
            window.layoutIfNeeded()
            window.displayIfNeeded()
            let report = """
            render-editor: window frame \(NSStringFromRect(window.frame)), content \
            \(NSStringFromSize(window.contentLayoutRect.size)), key=\(window.isKeyWindow), \
            active=\(NSApp.isActive), policy=\(NSApp.activationPolicy().rawValue), \
            mainMenuItems=\(NSApp.mainMenu?.items.map(\.title) ?? [])
            """
            print(report)
            Self.dumpToolbar(window)
            guard let rep = Self.render(window) else { Self.fail("render failed") }
            guard let data = rep.representation(using: .png, properties: [:]) else { Self.fail("png encode failed") }
            do {
                try data.write(to: output)
            } catch {
                Self.fail("write failed: \(error.localizedDescription)")
            }
            print("render-editor: wrote \(output.path) (\(rep.pixelsWide)x\(rep.pixelsHigh))")
            // Optional second opinion from the window server itself (what is really
            // on screen). Needs Screen Recording permission for the calling process.
            if ProcessInfo.processInfo.environment["SHOTHOUND_RENDER_SCREENCAPTURE"] == "1" {
                let scURL = output.deletingPathExtension().appendingPathExtension("screen.png")
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "-o", "-l\(window.windowNumber)", scURL.path]
                try? p.run()
                p.waitUntilExit()
                print("render-editor: screencapture -l\(window.windowNumber) status \(p.terminationStatus) -> \(scURL.path)")
            }
            exit(0)
        }
    }

    /// Renders the window frame view (title bar + content) via the view hierarchy.
    /// CGWindowListCreateImage is unavailable in the macOS 15+ SDK and would need
    /// Screen Recording permission anyway.
    private static func render(_ window: NSWindow) -> NSBitmapImageRep? {
        guard let content = window.contentView else { return nil }
        let root = content.superview ?? content
        let bounds = root.bounds
        guard let rep = root.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        root.cacheDisplay(in: bounds, to: rep)
        return rep
    }

    private static func dumpToolbar(_ window: NSWindow) {
        func walk(_ view: NSView, depth: Int) {
            guard depth < 6 else { return }
            if view is NSControl || view is EditorToolbarView {
                let frame = view.convert(view.bounds, to: nil)
                print("  \(String(repeating: "  ", count: depth))\(type(of: view)) \(NSStringFromRect(frame)) hidden=\(view.isHiddenOrHasHiddenAncestor)")
            }
            for sub in view.subviews { walk(sub, depth: depth + 1) }
        }
        if let content = window.contentView { walk(content, depth: 0) }
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("render-editor: \(message)\n".utf8))
        exit(1)
    }
}
