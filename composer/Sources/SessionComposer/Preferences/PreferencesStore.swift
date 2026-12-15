import Foundation

/// Model + effort choice. `nil` means "Default" (no override passed to the CLI).
struct LaunchPreference: Codable, Equatable, Sendable {
    var model: String?
    var effort: String?
}

struct RecentProject: Codable, Equatable, Sendable {
    var path: String
    var lastOpened: Date
}

struct PreferencesData: Codable {
    var version = 1
    var lastAgent: AgentID?
    var lastProjectPath: String?
    var recents: [RecentProject] = []
    var favorites: [String] = []
    /// Last successful choice per agent.
    var agentPreferences: [String: LaunchPreference] = [:]
    /// Last successful choice per (agent, project).
    var projectPreferences: [String: LaunchPreference] = [:]
}

/// Launcher-only state, stored in its own file. Never touches agent settings
/// and never stores prompt text.
final class PreferencesStore {
    static let maxRecents = 10

    static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/session-composer/preferences.json")
    }

    private(set) var data: PreferencesData

    init() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let raw = try? Data(contentsOf: Self.fileURL),
           let decoded = try? decoder.decode(PreferencesData.self, from: raw) {
            data = decoded
        } else {
            data = PreferencesData()
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let raw = try? encoder.encode(data) else { return }
        try? FileManager.default.createDirectory(at: Self.fileURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? raw.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Model / effort resolution

    private static func projectKey(_ agent: AgentID, _ path: String) -> String { "\(agent.rawValue)|\(path)" }

    /// Resolution order: project-specific → last-used for agent → nil (agent default).
    func preference(for agent: AgentID, project: String?) -> LaunchPreference? {
        if let project, let pref = data.projectPreferences[Self.projectKey(agent, project)] { return pref }
        return data.agentPreferences[agent.rawValue]
    }

    func recordLaunch(agent: AgentID, project: String, preference: LaunchPreference) {
        data.agentPreferences[agent.rawValue] = preference
        data.projectPreferences[Self.projectKey(agent, project)] = preference
        data.lastAgent = agent
        data.lastProjectPath = project
        touchRecent(project)
        save()
    }

    // MARK: Projects

    func rememberSelection(_ path: String) {
        data.lastProjectPath = path
        save()
    }

    private func touchRecent(_ path: String) {
        data.recents.removeAll { $0.path == path }
        data.recents.insert(RecentProject(path: path, lastOpened: Date()), at: 0)
        if data.recents.count > Self.maxRecents { data.recents.removeLast(data.recents.count - Self.maxRecents) }
    }

    func addRecent(_ path: String) {
        touchRecent(path)
        save()
    }

    func removeRecent(_ path: String) {
        data.recents.removeAll { $0.path == path }
        if data.lastProjectPath == path { data.lastProjectPath = nil }
        save()
    }

    func isFavorite(_ path: String) -> Bool { data.favorites.contains(path) }

    func toggleFavorite(_ path: String) {
        if let index = data.favorites.firstIndex(of: path) {
            data.favorites.remove(at: index)
        } else {
            data.favorites.append(path)
        }
        save()
    }
}
