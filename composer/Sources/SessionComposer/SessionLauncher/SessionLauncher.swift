import Foundation

struct LaunchRequest: Sendable {
    var agent: AgentID
    var project: Project
    var model: String?
    var effort: String?
    var prompt: String
}

enum LaunchError: LocalizedError {
    case projectMissing(String)
    case notInsideCMUX

    var errorDescription: String? {
        switch self {
        case .projectMissing(let path): return "The folder \(path) no longer exists."
        case .notInsideCMUX: return "Open the launcher from the cmux toolbar so it can create a workspace."
        }
    }
}

/// Starts a normal interactive agent session in a new cmux workspace.
///
/// Safety: every argument is single-quoted for zsh; the optional prompt is
/// written to a private (0600) file that the one-shot script reads and deletes
/// before starting the agent, so multiline text never touches shell history
/// or a command line.
enum SessionLauncher {
    static var runDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/session-composer/run")
    }

    static func launch(_ request: LaunchRequest) async throws -> CMUX.WorkspaceResult {
        guard CMUX.isInsideCMUX else { throw LaunchError.notInsideCMUX }
        guard request.project.exists else { throw LaunchError.projectMissing(request.project.abbreviatedPath) }

        let fm = FileManager.default
        try fm.createDirectory(at: runDirectory, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        let token = UUID().uuidString
        let scriptURL = runDirectory.appendingPathComponent("\(token).zsh")
        let promptURL = runDirectory.appendingPathComponent("\(token).prompt")

        let prompt = request.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prompt.isEmpty {
            guard fm.createFile(atPath: promptURL.path, contents: Data(prompt.utf8),
                                attributes: [.posixPermissions: 0o600]) else {
                throw ProcessError.failed("Could not stage the initial prompt.")
            }
        }
        let script = makeScript(request)
        guard fm.createFile(atPath: scriptURL.path, contents: Data(script.utf8),
                            attributes: [.posixPermissions: 0o600]) else {
            try? fm.removeItem(at: promptURL)
            throw ProcessError.failed("Could not stage the launch script.")
        }

        let name = "\(request.project.name) · \(request.agent.workspaceTitle)"
        do {
            return try await CMUX.newWorkspace(name: name, cwd: request.project.path,
                                               command: "zsh \(quote(scriptURL.path))")
        } catch {
            try? fm.removeItem(at: scriptURL)
            try? fm.removeItem(at: promptURL)
            throw error
        }
    }

    /// The exact command line that will run (prompt shown as a placeholder).
    static func preview(_ request: LaunchRequest) -> String {
        var parts = executablePrefix(request.agent)
        parts += providerArguments(request)
        return parts.joined(separator: " ")
    }

    private static func providerArguments(_ request: LaunchRequest) -> [String] {
        Providers.provider(for: request.agent.provider)
            .launchArguments(model: request.model, effort: request.effort)
    }

    /// Same command the account's direct cmux action runs.
    private static func executablePrefix(_ agent: AgentID) -> [String] { agent.executablePrefix }

    private static func makeScript(_ request: LaunchRequest) -> String {
        let args = providerArguments(request).map(quote).joined(separator: " ")
        let prefix = executablePrefix(request.agent).joined(separator: " ")
        let dir = quote(request.project.path)
        return """
        # Session Composer one-shot launcher — deletes itself on start.
        self_path=${0:A}
        prompt_file=${self_path:r}.prompt
        prompt=""
        if [[ -f $prompt_file ]]; then prompt=$(<$prompt_file); rm -f -- $prompt_file; fi
        rm -f -- $self_path
        cd -- \(dir) || { print -u2 -r -- "Session Composer: cannot enter folder" \(dir); exit 1; }
        args=(\(args))
        if [[ -n $prompt ]]; then args+=(-- "$prompt"); fi
        unset prompt prompt_file self_path
        \(prefix) "${args[@]}"

        """
    }

    static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
