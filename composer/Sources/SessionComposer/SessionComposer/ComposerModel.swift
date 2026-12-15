import AppKit
import Observation

enum PopoverKind: Hashable { case project, agent, model, effort }

enum CatalogStatus: Equatable {
    case loading
    case ready
    case refreshing
    /// Discovery failed; `catalog` (if any) is the last valid cache.
    case failed(String)
}

@MainActor
@Observable
final class ComposerModel {
    // Selection
    private(set) var agent: AgentID
    private(set) var project: Project?
    private(set) var model: String?
    private(set) var effort: String?
    var prompt: String = ""

    // UI state
    var popover: PopoverKind? {
        didSet { if popover == nil, oldValue != nil { promptFocusToken += 1 } }
    }
    var projectSearch: String = ""
    var showAllRecents = false
    var isLaunching = false
    var errorMessage: String?
    var promptFocusToken = 0

    // Data
    private(set) var catalogs: [ProviderKind: ModelCatalog] = [:]
    private(set) var catalogStatus: [ProviderKind: CatalogStatus] = [:]
    private(set) var projectsVersion = 0

    @ObservationIgnored let store = PreferencesStore()
    @ObservationIgnored var onFinished: ((_ launched: Bool) -> Void)?
    @ObservationIgnored var onBrowse: (() -> Void)?

    init(agent: AgentID?) {
        self.agent = agent ?? AgentID.configured(store.data.lastAgent) ?? .fallback
        if let last = store.data.lastProjectPath {
            let candidate = Project(path: last, lastOpened: nil, isFavorite: store.isFavorite(last))
            if candidate.exists { project = candidate }
        }
        applyPreferences()
        for kind in [ProviderKind.claude, .codex] { loadCatalog(kind) }
    }

    // MARK: Derived

    var provider: ModelProvider { Providers.provider(for: agent.provider) }
    var catalog: ModelCatalog? { catalogs[agent.provider] }
    var status: CatalogStatus { catalogStatus[agent.provider] ?? .loading }
    var defaults: AgentDefaults { provider.defaults(for: agent, catalog: catalog) }

    var selectedModel: ModelOption? { catalog?.model(model) }

    var modelLabel: String {
        guard let model else { return "Default" }
        return catalog?.model(model)?.displayName ?? model
    }

    /// Chip text: when no override is chosen, show what will actually run
    /// if the agent's configuration tells us, otherwise "Default model".
    var modelChipLabel: String {
        if model != nil { return modelLabel }
        if let id = defaults.modelID { return catalog?.model(id)?.displayName ?? id }
        return "Default model"
    }

    var effortChipLabel: String {
        if effort != nil { return effortLabel }
        if let configured = defaults.effortID { return EffortCopy.option(configured).label }
        if let modelDefault = (selectedModel ?? catalog?.model(defaults.modelID))?.defaultEffort {
            return EffortCopy.option(modelDefault).label
        }
        return "Default effort"
    }

    var defaultModelDescription: String {
        guard let id = defaults.modelID else {
            return agent.provider == .claude ? "The account's own model setting" : "Codex's default model"
        }
        let name = catalog?.model(id)?.displayName ?? id
        return "\(name), from your \(agent.provider == .claude ? "settings" : "config.toml")"
    }

    var availableEfforts: [EffortOption] {
        guard let catalog else { return [] }
        if let model { return catalog.model(model)?.efforts ?? [] }
        // Default model: efforts of the model the agent will actually use.
        if let resolved = catalog.model(defaults.modelID) { return resolved.efforts }
        return catalog.defaultModelEfforts
    }

    var effortLabel: String {
        guard let effort else { return "Default" }
        return availableEfforts.first { $0.id == effort }?.label ?? EffortCopy.option(effort).label
    }

    var defaultEffortDescription: String {
        let configured = defaults.effortID
        if let configured { return "Uses your configured level (\(EffortCopy.option(configured).label))" }
        if let modelDefault = (selectedModel ?? catalog?.model(defaults.modelID))?.defaultEffort {
            return "Model default (\(EffortCopy.option(modelDefault).label))"
        }
        return agent.provider == .claude ? "Claude Code chooses per model" : "Codex default"
    }

    /// Non-nil when the current combination cannot be launched.
    var blockingIssue: String? {
        guard let project else { return "Select a project folder" }
        if !project.exists { return "\(project.abbreviatedPath) no longer exists" }
        if let model, let catalog, catalog.source != .documented, catalog.model(model) == nil {
            return "\(model) is not in the current \(agent.provider == .codex ? "Codex" : "Claude") model list"
        }
        if let effort, catalog != nil, !availableEfforts.isEmpty, !availableEfforts.contains(where: { $0.id == effort }) {
            return "\(modelLabel) does not support \(EffortCopy.option(effort).label) effort"
        }
        return nil
    }

    var canStart: Bool { blockingIssue == nil && !isLaunching }

    // MARK: Projects

    var recentProjects: [Project] {
        _ = projectsVersion
        return store.data.recents.map {
            Project(path: $0.path, lastOpened: $0.lastOpened, isFavorite: store.isFavorite($0.path))
        }
    }

    var favoriteProjects: [Project] {
        _ = projectsVersion
        let recents = Dictionary(store.data.recents.map { ($0.path, $0.lastOpened) }, uniquingKeysWith: { a, _ in a })
        return store.data.favorites.map { Project(path: $0, lastOpened: recents[$0], isFavorite: true) }
    }

    func selectProject(_ project: Project) {
        withMotion(Theme.Motion.quick) {
            self.project = Project(path: project.path, lastOpened: project.lastOpened,
                                   isFavorite: store.isFavorite(project.path))
        }
        store.rememberSelection(project.path)
        errorMessage = nil
        applyPreferences()
    }

    func selectFolder(_ url: URL) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            errorMessage = "\(url.lastPathComponent) is not a folder."
            return
        }
        let path = Project.normalizedPath(url)
        store.addRecent(path)
        projectsVersion += 1
        selectProject(Project(path: path, lastOpened: Date(), isFavorite: store.isFavorite(path)))
    }

    func toggleFavorite(_ project: Project) {
        store.toggleFavorite(project.path)
        projectsVersion += 1
        if self.project?.path == project.path { self.project?.isFavorite = store.isFavorite(project.path) }
    }

    func removeRecent(_ project: Project) {
        store.removeRecent(project.path)
        projectsVersion += 1
    }

    // MARK: Agent / model / effort

    func selectAgent(_ agent: AgentID) {
        guard agent != self.agent else { return }
        withMotion { self.agent = agent }
        errorMessage = nil
        applyPreferences()
        if catalogs[agent.provider] == nil { loadCatalog(agent.provider) }
    }

    func selectModel(_ id: String?) {
        model = id
        let efforts = availableEfforts
        if let effort, !efforts.isEmpty, !efforts.contains(where: { $0.id == effort }) {
            // Incompatible: fall back to the model's documented default.
            let documented = selectedModel?.defaultEffort
            self.effort = efforts.contains(where: { $0.id == documented }) ? documented : nil
        }
    }

    func selectEffort(_ id: String?) { effort = id }

    /// project-specific → last-used for agent → agent's own default.
    private func applyPreferences() {
        let pref = store.preference(for: agent, project: project?.path)
        model = pref?.model
        effort = pref?.effort
    }

    // MARK: Catalogs

    func loadCatalog(_ kind: ProviderKind) {
        if catalogs[kind] == nil {
            if let cached = CatalogCache.load(kind) {
                catalogs[kind] = cached
            } else if let fallback = Providers.provider(for: kind).fallbackCatalog(for: agent) {
                catalogs[kind] = fallback
            }
        }
        refreshCatalog(kind)
    }

    func refreshCatalog(_ kind: ProviderKind) {
        if catalogStatus[kind] == .refreshing { return }
        catalogStatus[kind] = catalogs[kind] == nil ? .loading : .refreshing
        let provider = Providers.provider(for: kind)
        let agent = self.agent
        Task { [weak self] in
            do {
                let fresh = try await provider.discover(for: agent)
                CatalogCache.store(fresh)
                guard let self else { return }
                withMotion(Theme.Motion.quick) {
                    self.catalogs[kind] = fresh
                    self.catalogStatus[kind] = .ready
                }
            } catch {
                guard let self else { return }
                self.catalogStatus[kind] = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Actions

    func start() {
        guard canStart, let project else { return }
        isLaunching = true
        errorMessage = nil
        let request = LaunchRequest(agent: agent, project: project, model: model, effort: effort, prompt: prompt)
        let preference = LaunchPreference(model: model, effort: effort)
        Task { [weak self] in
            do {
                _ = try await SessionLauncher.launch(request)
                guard let self else { return }
                self.store.recordLaunch(agent: request.agent, project: request.project.path, preference: preference)
                self.prompt = ""
                self.onFinished?(true)
            } catch {
                guard let self else { return }
                self.isLaunching = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func launch(_ project: Project) {
        selectProject(project)
        start()
    }

    func cancel() { onFinished?(false) }

    func toggle(_ kind: PopoverKind) {
        popover = popover == kind ? nil : kind
    }

    func browse() {
        popover = nil
        onBrowse?()
    }
}
