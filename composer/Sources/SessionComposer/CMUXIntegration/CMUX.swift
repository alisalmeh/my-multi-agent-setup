import AppKit
import CoreGraphics

/// Talks to cmux only through its official CLI (`cmux new-workspace`), which
/// works because the launcher is started from inside a cmux terminal.
enum CMUX {
    static var bundleIdentifier: String {
        ProcessInfo.processInfo.environment["CMUX_BUNDLE_ID"] ?? "com.cmuxterm.app"
    }

    static var cliPath: String? {
        let env = ProcessInfo.processInfo.environment
        let candidates = [env["CMUX_BUNDLED_CLI_PATH"], "/Applications/cmux.app/Contents/Resources/bin/cmux"]
        return candidates.compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// True when started from a cmux terminal (required for socket access).
    static var isInsideCMUX: Bool {
        ProcessInfo.processInfo.environment["CMUX_SURFACE_ID"] != nil
    }

    static var runningApp: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first
    }

    static func activate() {
        runningApp?.activate()
    }

    /// The screen showing cmux's frontmost window (window bounds are public
    /// CoreGraphics metadata; no screen-recording permission is involved).
    @MainActor static func screenOfFrontWindow() -> NSScreen? {
        guard let pid = runningApp?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width > 200 else { continue }
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            let center = CGPoint(x: bounds.midX, y: primaryHeight - bounds.midY)
            return NSScreen.screens.first { $0.frame.contains(center) }
        }
        return nil
    }

    struct WorkspaceResult { var reference: String }

    static func newWorkspace(name: String, cwd: String, command: String) async throws -> WorkspaceResult {
        guard let cli = cliPath else { throw ProcessError.notFound("cmux") }
        let output = try await ProcessRunner.run(cli, [
            "new-workspace", "--name", name, "--cwd", cwd, "--command", command, "--focus", "true",
        ], timeout: 15)
        guard output.status == 0 else {
            let message = [output.stderr, output.stdout]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? "cmux exited with status \(output.status)."
            throw ProcessError.failed(message)
        }
        return WorkspaceResult(reference: output.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
