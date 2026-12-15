import Foundation

/// Discovers models via the installed Codex app-server's documented
/// `model/list` JSON-RPC method, using the existing signed-in account.
/// Nothing is hard-coded: names, descriptions and efforts come from Codex.
struct CodexProvider: ModelProvider {
    let kind: ProviderKind = .codex

    func discover(for agent: AgentID) async throws -> ModelCatalog {
        guard let codex = ExecutableLocator.find("codex") else { throw ProcessError.notFound("codex") }
        let version = try? await ProcessRunner.run(codex, ["--version"], timeout: 10).stdout
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let env = agent.processEnvironment
        let models = try await Task.detached(priority: .userInitiated) {
            try AppServerSession.listModels(codexPath: codex, environment: env, timeout: 20)
        }.value
        guard !models.isEmpty else { throw ProcessError.failed("Codex returned no models.") }
        let fallbackEfforts = models.first(where: \.isProviderDefault)?.efforts ?? models[0].efforts
        return ModelCatalog(provider: .codex, models: models, fetchedAt: Date(), source: .live,
                            defaultModelEfforts: fallbackEfforts, agentVersion: version)
    }

    /// No built-in list: without discovery or cache only "Default" is offered.
    func fallbackCatalog(for agent: AgentID) -> ModelCatalog? { nil }

    func defaults(for agent: AgentID, catalog: ModelCatalog?) -> AgentDefaults {
        let config = Self.readTopLevelConfig(home: agent.codexHome)
        let configured = config["model"]
        let providerDefault = catalog?.models.first(where: \.isProviderDefault)
        let modelID = configured ?? providerDefault?.id
        let label = catalog?.model(modelID)?.displayName ?? modelID ?? "Codex default"
        return AgentDefaults(modelID: modelID, modelLabel: label, effortID: config["model_reasoning_effort"])
    }

    func launchArguments(model: String?, effort: String?) -> [String] {
        var args: [String] = []
        if let model { args += ["--model", model] }
        // The installed CLI has no dedicated effort flag; `-c` is the
        // documented override and only affects this session.
        if let effort { args += ["-c", "model_reasoning_effort=\"\(effort)\""] }
        return args
    }

    /// Reads simple top-level `key = "value"` pairs from <CODEX_HOME>/config.toml
    /// (before the first [table]). Read-only.
    static func readTopLevelConfig(home: URL) -> [String: String] {
        let url = home.appendingPathComponent("config.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var result: [String: String] = [:]
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { break }
            guard !line.hasPrefix("#"), let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard value.hasPrefix("\""), let end = value.dropFirst().firstIndex(of: "\"") else { continue }
            value = String(value[value.index(after: value.startIndex)..<end])
            result[key] = value
        }
        return result
    }
}

/// Minimal newline-delimited JSON-RPC client for `codex app-server` (stdio).
private enum AppServerSession {
    static func listModels(codexPath: String, environment: [String: String], timeout: TimeInterval) throws -> [ModelOption] {
        let process = Process()
        if !environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        }
        process.executableURL = URL(fileURLWithPath: codexPath)
        process.arguments = ["app-server"]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
        }

        let reader = LineReader(handle: output.fileHandleForReading)
        let deadline = Date().addingTimeInterval(timeout)

        func send(_ object: [String: Any]) throws {
            var data = try JSONSerialization.data(withJSONObject: object)
            data.append(0x0A)
            try input.fileHandleForWriting.write(contentsOf: data)
        }

        func response(id: Int) throws -> [String: Any] {
            while Date() < deadline {
                guard let line = reader.nextLine(until: deadline) else { break }
                guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                      (object["id"] as? Int) == id else { continue }
                if let error = object["error"] as? [String: Any] {
                    throw ProcessError.failed("Codex: \(error["message"] as? String ?? "request failed")")
                }
                return object["result"] as? [String: Any] ?? [:]
            }
            throw ProcessError.timedOut("Codex app-server")
        }

        try send(["id": 1, "method": "initialize",
                  "params": ["clientInfo": ["name": "session-composer", "title": "Session Composer", "version": "1.0"]]])
        _ = try response(id: 1)
        try send(["method": "initialized"])

        var models: [ModelOption] = []
        var cursor: String?
        var requestID = 2
        repeat {
            var params: [String: Any] = [:]
            if let cursor { params["cursor"] = cursor }
            try send(["id": requestID, "method": "model/list", "params": params])
            let result = try response(id: requestID)
            for entry in result["data"] as? [[String: Any]] ?? [] {
                if let model = parse(entry) { models.append(model) }
            }
            cursor = result["nextCursor"] as? String
            requestID += 1
        } while cursor != nil && requestID < 12
        return models
    }

    private static func parse(_ entry: [String: Any]) -> ModelOption? {
        guard let id = (entry["model"] as? String) ?? (entry["id"] as? String) else { return nil }
        if entry["hidden"] as? Bool == true { return nil }
        let efforts = (entry["supportedReasoningEfforts"] as? [[String: Any]] ?? []).compactMap { option -> EffortOption? in
            guard let value = option["reasoningEffort"] as? String else { return nil }
            return EffortCopy.option(value, detail: option["description"] as? String)
        }
        return ModelOption(id: id,
                           displayName: entry["displayName"] as? String ?? id,
                           detail: entry["description"] as? String ?? "",
                           efforts: efforts,
                           defaultEffort: entry["defaultReasoningEffort"] as? String,
                           isProviderDefault: entry["isDefault"] as? Bool ?? false)
    }
}

/// Blocking line reader with a deadline, used on a background thread.
private final class LineReader {
    private let handle: FileHandle
    private var buffer = Data()
    private let lock = NSCondition()
    private var eof = false

    init(handle: FileHandle) {
        self.handle = handle
        handle.readabilityHandler = { [weak self] h in
            guard let self else { return }
            let chunk = h.availableData
            self.lock.lock()
            if chunk.isEmpty { self.eof = true; h.readabilityHandler = nil } else { self.buffer.append(chunk) }
            self.lock.broadcast()
            self.lock.unlock()
        }
    }

    deinit { handle.readabilityHandler = nil }

    func nextLine(until deadline: Date) -> String? {
        lock.lock(); defer { lock.unlock() }
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<newline]
                buffer.removeSubrange(buffer.startIndex...newline)
                return String(decoding: line, as: UTF8.self)
            }
            if eof { return nil }
            if !lock.wait(until: deadline) { return nil }
        }
    }
}
