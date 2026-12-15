import Foundation

enum ProcessError: LocalizedError {
    case notFound(String)
    case timedOut(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let name): return "Could not find `\(name)` on this Mac."
        case .timedOut(let what): return "\(what) did not respond in time."
        case .failed(let message): return message
        }
    }
}

/// Finds real executables, skipping cmux's per-terminal wrapper shims (those
/// are only wanted for the interactive session itself, which runs inside cmux).
enum ExecutableLocator {
    static func find(_ name: String) -> String? {
        var dirs = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":").map(String.init)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        dirs += ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/.npm-global/bin", "/usr/bin"]
        for dir in dirs where !dir.contains("cmux-cli-shims") {
            let candidate = (dir as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }
}

enum ProcessRunner {
    struct Output: Sendable {
        var status: Int32
        var stdout: String
        var stderr: String
    }

    /// Runs a short-lived command off the main thread.
    static func run(_ executable: String, _ arguments: [String],
                    environment: [String: String]? = nil,
                    timeout: TimeInterval = 10) async throws -> Output {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                if let environment { process.environment = environment }
                let out = Pipe(), err = Pipe()
                process.standardOutput = out
                process.standardError = err
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch {
                    continuation.resume(throwing: error); return
                }
                let deadline = DispatchTime.now() + timeout
                DispatchQueue.global().asyncAfter(deadline: deadline) {
                    if process.isRunning { process.terminate() }
                }
                let stdoutData = out.fileHandleForReading.readDataToEndOfFile()
                let stderrData = err.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if process.terminationReason == .uncaughtSignal {
                    continuation.resume(throwing: ProcessError.timedOut((executable as NSString).lastPathComponent))
                    return
                }
                continuation.resume(returning: Output(
                    status: process.terminationStatus,
                    stdout: String(decoding: stdoutData, as: UTF8.self),
                    stderr: String(decoding: stderrData, as: UTF8.self)))
            }
        }
    }
}
