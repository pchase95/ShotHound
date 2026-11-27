import AppKit

// Headless self-test: must run before NSApplication is created so it works
// without a window server session.
if CommandLine.arguments.contains("--selftest") {
    exit(SelfTest.run())
}

// Debug render harness (never registers hotkeys, status item or login item).
RenderHarnessDelegate.runIfRequested()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
