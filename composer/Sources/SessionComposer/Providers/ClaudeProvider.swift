import Foundation

/// Claude Code exposes no model-listing command, so models come from a
/// maintained list of the official aliases (each alias resolves to the latest
/// model of its family). These are marked `.documented`: availability for a
/// given account is not verified. Effort levels ARE discovered from the
/// installed CLI's own `--help` text.
struct ClaudeProvider: ModelProvider {
    let kind: ProviderKind = .claude

    /// Aliases documented by `claude --help` ("fable", "opus", "sonnet") plus
    /// "haiku"; display versions match the Claude Desktop model menu as of
    /// December 2026.
    static let documentedModels: [(id: String, name: String, detail: String)] = [
        ("opus", "Opus 5.5", "Deep reasoning for complex engineering"),
        ("fable", "Fable 5.2", "Frontier model for the hardest problems"),
        ("sonnet", "Sonnet 5.5", "Fast, capable everyday coding"),
        ("haiku", "Haiku 5.5", "Quickest, for lightweight tasks"),
    ]

    static let documentedEfforts = ["low", "medium", "high", "xhigh", "max"]

    func discover(for agent: AgentID) async throws -> ModelCatalog {
        guard let claude = ExecutableLocator.find("claude") else { throw ProcessError.notFound("claude") }
        async let help = ProcessRunner.run(claude, ["--help"], timeout: 15)
        async let version = ProcessRunner.run(claude, ["--version"], timeout: 15)
        let helpText = try await help.stdout
        let versionText = (try? await version.stdout)?.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let efforts = Self.parseEfforts(helpText), !efforts.isEmpty else {
            throw ProcessError.failed("The installed Claude Code does not document --effort levels.")
        }
        guard helpText.contains("--model") else {
            throw ProcessError.failed("The installed Claude Code does not support --model.")
        }
        return catalog(efforts: efforts, source: .documented, version: versionText)
    }

    func fallbackCatalog(for agent: AgentID) -> ModelCatalog? {
        catalog(efforts: Self.documentedEfforts, source: .documented, version: nil)
    }

    private func catalog(efforts: [String], source: CatalogSource, version: String?) -> ModelCatalog {
        let effortOptions = efforts.map { EffortCopy.option($0) }
        let models = Self.documentedModels.map {
            ModelOption(id: $0.id, displayName: $0.name, detail: $0.detail,
                        efforts: effortOptions, defaultEffort: nil, isProviderDefault: false)
        }
        return ModelCatalog(provider: .claude, models: models, fetchedAt: Date(), source: source,
                            defaultModelEfforts: effortOptions, agentVersion: version)
    }

    /// Parses "--effort <level> ... (low, medium, high, xhigh, max)".
    static func parseEfforts(_ help: String) -> [String]? {
        guard let range = help.range(of: "--effort") else { return nil }
        let tail = help[range.upperBound...].prefix(400)
        guard let open = tail.firstIndex(of: "("), let close = tail[open...].firstIndex(of: ")") else { return nil }
        let inner = tail[tail.index(after: open)..<close]
        let levels = inner.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.allSatisfy { $0.isLetter } }
        return levels.isEmpty ? nil : levels
    }

    func defaults(for agent: AgentID, catalog: ModelCatalog?) -> AgentDefaults {
        var modelID: String?
        var effortID: String?
        if let dir = agent.claudeConfigDirectory,
           let data = try? Data(contentsOf: dir.appendingPathComponent("settings.json")),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            modelID = json["model"] as? String
            effortID = json["effortLevel"] as? String
        }
        let label: String
        if let modelID {
            label = catalog?.model(modelID)?.displayName ?? modelID
        } else {
            label = "Account default"
        }
        return AgentDefaults(modelID: modelID, modelLabel: label, effortID: effortID)
    }

    func launchArguments(model: String?, effort: String?) -> [String] {
        var args: [String] = []
        if let model { args += ["--model", model] }
        if let effort { args += ["--effort", effort] }
        return args
    }
}
