import Foundation

/// A reasoning-effort level as reported (or documented) for a model.
struct EffortOption: Codable, Hashable, Identifiable, Sendable {
    var id: String            // value passed to the CLI, e.g. "high"
    var label: String         // "High"
    var detail: String        // one-line description
    var higherUsage: Bool     // expensive modes get a subtle marker
    var isSpecialMode: Bool   // not an ordinary effort level (listed separately)
}

struct ModelOption: Codable, Hashable, Identifiable, Sendable {
    var id: String            // identifier / alias passed via --model
    var displayName: String
    var detail: String
    var efforts: [EffortOption]
    var defaultEffort: String?
    var isProviderDefault: Bool
}

enum CatalogSource: String, Codable, Sendable {
    /// Discovered just now from the installed agent.
    case live
    /// Loaded from the local cache; a refresh is pending or has failed.
    case cached
    /// Maintained list from official documentation; per-account availability unverified.
    case documented
}

struct ModelCatalog: Codable, Sendable {
    var provider: ProviderKind
    var models: [ModelOption]
    var fetchedAt: Date
    var source: CatalogSource
    /// Efforts offered when no model override is chosen.
    var defaultModelEfforts: [EffortOption]
    var agentVersion: String?

    func model(_ id: String?) -> ModelOption? {
        guard let id else { return nil }
        return models.first { $0.id == id }
    }
}

/// What the agent will use when the launcher applies no override
/// (read from the agent's own configuration; never written).
struct AgentDefaults: Sendable {
    var modelID: String?
    var modelLabel: String
    var effortID: String?
}

enum EffortCopy {
    static let known: [String: (label: String, detail: String)] = [
        "minimal": ("Minimal", "Fastest, least deliberate"),
        "low": ("Low", "Faster responses"),
        "medium": ("Medium", "Balanced daily development"),
        "high": ("High", "Complex engineering tasks"),
        "xhigh": ("XHigh", "Extended reasoning for hard problems"),
        "max": ("Max", "Maximum reasoning depth"),
        "ultra": ("Ultra", "Deepest reasoning available"),
    ]
    static let higherUsage: Set<String> = ["xhigh", "max", "ultra", "persistent"]
    static let ordinary: Set<String> = ["minimal", "low", "medium", "high", "xhigh", "max", "ultra"]

    static func option(_ id: String, detail: String? = nil) -> EffortOption {
        let copy = known[id]
        let label = copy?.label ?? id.prefix(1).uppercased() + id.dropFirst()
        return EffortOption(id: id,
                            label: label,
                            detail: detail ?? copy?.detail ?? "",
                            higherUsage: higherUsage.contains(id),
                            isSpecialMode: !ordinary.contains(id))
    }
}

protocol ModelProvider: Sendable {
    var kind: ProviderKind { get }
    /// Discover models and capabilities from the installed agent.
    func discover(for agent: AgentID) async throws -> ModelCatalog
    /// Built-in fallback used only when there is neither cache nor discovery.
    func fallbackCatalog(for agent: AgentID) -> ModelCatalog?
    /// The agent's configured defaults (read-only).
    func defaults(for agent: AgentID, catalog: ModelCatalog?) -> AgentDefaults
    /// CLI tokens after the executable, excluding the prompt.
    func launchArguments(model: String?, effort: String?) -> [String]
}

enum Providers {
    static func provider(for kind: ProviderKind) -> ModelProvider {
        switch kind {
        case .claude: return ClaudeProvider()
        case .codex: return CodexProvider()
        }
    }
}

/// JSON cache of the most recent valid catalogue per provider.
enum CatalogCache {
    static var directory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SessionComposer", isDirectory: true)
    }

    private static func url(_ kind: ProviderKind) -> URL {
        directory.appendingPathComponent("catalog-\(kind.rawValue).json")
    }

    static func load(_ kind: ProviderKind) -> ModelCatalog? {
        guard let data = try? Data(contentsOf: url(kind)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var catalog = try? decoder.decode(ModelCatalog.self, from: data) else { return nil }
        if catalog.source == .live { catalog.source = .cached }
        return catalog
    }

    static func store(_ catalog: ModelCatalog) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(catalog) {
            try? data.write(to: url(catalog.provider), options: .atomic)
        }
    }
}
