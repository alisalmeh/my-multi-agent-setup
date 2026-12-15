import AppKit

// Single instance: a second click while the composer is open just focuses it.
let bundleID = Bundle.main.bundleIdentifier ?? "local.session-composer"
let me = ProcessInfo.processInfo.processIdentifier
if let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    .first(where: { $0.processIdentifier != me }) {
    existing.activate()
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
