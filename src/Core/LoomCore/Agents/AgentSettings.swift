import Foundation

// Per-agent local settings (enabled, program path, default model): locating executables in
// the login-shell PATH, saving changes in Store and the DaemonClient accessors.

public struct LocalAgentSettings: Identifiable, Equatable {
  public internal(set) var acp: ACPLauncher? = nil
  public var toolApprovals: Bool { acp != nil || agent.supportsToolApproval }
  let environment: LaunchEnvironment
  public let agent: Agent
  public let enabled: Bool
  public let path: String?
  public let model: String?
  public let resolvedPath: String?
  public var id: Agent { agent }
  public var available: Bool { enabled && resolvedPath != nil }

  public func executable() throws -> URL {
    guard enabled else {
      throw LoomError("\(agent.name) is disabled. Enable it in Agent Settings.")
    }
    guard let resolvedPath else {
      if agent == .loom {
        throw LoomError("Loom Agent 需要先在 Agent 设置里添加一个模型服务商。")
      }
      throw LoomError("Cannot find \(agent.name). Choose its executable in Agent Settings.")
    }
    return URL(fileURLWithPath: resolvedPath)
  }
}

extension Agent {
  public var supportsToolApproval: Bool { self != .opencode }
  public var supportsLiveSession: Bool { self != .opencode }
  public func executable() throws -> URL { try DaemonClient().agentSettings(self).executable() }
  public func diagnose() throws -> String {
    let report = try DaemonClient().diagnose(self)
    guard report["protocol"] == "ready", let path = report["executable"] else {
      throw LoomError(report["error"] ?? "Agent connection failed")
    }
    return path
  }

  public var name: String {
    switch self {
    case .codex: return "Codex"
    case .claude: return "Claude Code"
    case .opencode: return "OpenCode"
    case .loom: return "Loom Agent"
    case .acp(let key): return key + " (ACP)"
    }
  }

  func locate(path: String?, environment: LaunchEnvironment, command: String? = nil) -> String? {
    let fm = FileManager.default
    let env = ProcessInfo.processInfo.environment
    let home = fm.homeDirectoryForCurrentUser.path
    func usable(_ path: String) -> Bool {
      guard path.hasPrefix("/"), fm.isExecutableFile(atPath: path) else { return false }
      let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
      return (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    }
    if let override = path ?? (command?.hasPrefix("/") == true ? command : nil)
      ?? environment.launcherOverride(self)
    {
      return usable(override) ? override : nil
    }
    // A quick/fallback scan may recognize a launcher on the parent PATH. Only
    // that selected program's directory is added to the clean child snapshot.
    let quick =
      environment.source == "fallback"
      ? (env["PATH"] ?? "").components(separatedBy: ":").filter { $0.hasPrefix("/") } : []
    var directories = environment.searchDirectories + quick
    if isCustomACP {
      if command == "kimi" { directories.append(home + "/.kimi-code/bin") }
      directories.append(home + "/.cargo/bin")
    }
    if let match = directories.lazy.map({ $0 + "/" + (command ?? self.rawValue) }).first(
      where: usable)
    {
      return match
    }
    let nvm = home + "/.nvm/versions/node"
    let versions = (try? fm.contentsOfDirectory(atPath: nvm)) ?? []
    return versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
      .lazy.map { nvm + "/" + $0 + "/bin/" + (command ?? self.rawValue) }.first(where: usable)

  }
}

extension Store {
  public func agentSettings(_ agent: Agent, snapshot: LaunchEnvironment? = nil) throws
    -> LocalAgentSettings
  {
    let row = try rows(
      "SELECT enabled,path,model FROM local_agents WHERE agent=?", [agent.rawValue]
    ).first
    let path = row?[1]
    let snapshot = snapshot ?? environment
    if agent == .loom {
      // The Loom Agent runs inside loomd; it is usable once a model provider exists.
      return LocalAgentSettings(
        environment: snapshot, agent: agent, enabled: row?[0] != "0", path: nil, model: row?[2],
        resolvedPath: try providers().isEmpty
          ? nil : URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path)
    }
    let launcher = try acpLauncher(agent)
    return LocalAgentSettings(
      acp: launcher, environment: snapshot, agent: agent, enabled: row?[0] != "0", path: path,
      model: row?[2],
      resolvedPath: agent.locate(path: path, environment: snapshot, command: launcher?.command))
  }

  public func localAgents() throws -> [LocalAgentSettings] {
    try registeredAgents().map { try agentSettings($0) }
  }

  public func saveAgent(_ agent: Agent, enabled: Bool, path: String?, model: String?) throws {
    let path = path?.trimmingCharacters(in: .whitespacesAndNewlines)
    let explicit = path.flatMap { $0.isEmpty ? nil : ($0 as NSString).expandingTildeInPath }
    if let explicit,
      !explicit.hasPrefix("/")
        || (enabled && agent.locate(path: explicit, environment: environment) == nil)
    {
      throw LoomError("请选择可执行文件的绝对路径。")
    }
    let model = model?.trimmingCharacters(in: .whitespacesAndNewlines)
    let defaultModel = model.flatMap { $0.isEmpty ? nil : $0 }
    try validateModel(defaultModel)
    try rows(
      """
      INSERT INTO local_agents(agent,enabled,path,model) VALUES(?,?,?,?)
      ON CONFLICT(agent) DO UPDATE SET enabled=excluded.enabled,path=excluded.path,model=excluded.model
      """, [agent.rawValue, enabled ? "1" : "0", explicit, defaultModel])
  }

  func validateModel(_ model: String?) throws {
    if let model {
      guard !model.isEmpty, model.utf8.count <= 160, model.first != "-",
        model.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil
      else {
        throw LoomError("Invalid model identifier")
      }
    }
  }
}

extension LocalAgentSettings {
  public var environmentSource: String { environment.source }
  public var environmentWarning: String? { environment.warning }
  public var pathSource: String {
    if path != nil || acp?.command.hasPrefix("/") == true { return "selected" }
    if environment.launcherOverride(agent) != nil {
      return "override"
    }
    guard let resolvedPath else { return "missing" }
    let directory = URL(fileURLWithPath: resolvedPath).deletingLastPathComponent().path
    return (environment.values["PATH"] ?? "").components(separatedBy: ":").contains(directory)
      ? environment.source : "known-path"
  }

  public func diagnostics() -> [String: String] {
    var report = [
      "agent": agent.rawValue, "environment": environment.source, "pathSource": pathSource,
      "discovery": resolvedPath == nil ? "missing" : "installed", "protocol": "unchecked",
      "authentication": "unverified", "modelAccess": "untested",
      "capturedAt": ISO8601DateFormatter().string(from: environment.capturedAt),
    ]
    report["toolApproval"] = agent.supportsToolApproval ? "host" : "turn-only"
    report["sessionLifecycle"] = agent.supportsLiveSession ? "reusable" : "per-turn"
    report["environmentWarning"] = environment.warning
    do {
      let binary = try executable()
      if let acp {
        let caps = try acp.probe(agent: agent, executable: binary, snapshot: environment)
        report.merge(caps) { _, newer in newer }
        report["protocol"] = "ready"
        report["executable"] = binary.path
        report["toolApproval"] = "provider-request"
        report["readOnly"] = agent == .opencode ? "verified-profile" : "unverified"
        report["sessionLifecycle"] = agent == .opencode ? "per-turn" : "reusable"
        return report
      }
      report["executable"] = try agent.diagnose(executable: binary, snapshot: environment)
      report["protocol"] = "ready"
      if agent != .opencode {
        // Authentication status is advisory: restricted mode and custom gateways can
        // have a different identity from the CLI's generic account status.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let child = try environment.child(agent, executable: binary, cwd: dir)
        if (agent == .claude && child["ANTHROPIC_BASE_URL"] != nil)
          || (agent == .codex && child["OPENAI_BASE_URL"] != nil)
        {
          report["authentication"] = "custom-provider"
          report["providerSource"] =
            agent == .claude && environment.values["ANTHROPIC_BASE_URL"] == nil
            ? "user-settings" : environment.source
        } else {
          let p = try Transport(
            agent: agent, executable: binary,
            arguments: agent == .codex ? ["login", "status"] : ["auth", "status", "--json"],
            cwd: dir, snapshot: environment)
          defer { p.close() }
          let limit = ProcessInfo.processInfo.systemUptime + 6
          let (body, status) = try p.commandResult {
            if ProcessInfo.processInfo.systemUptime > limit {
              throw LoomError("Login status timed out")
            }
          }
          if agent == .claude, let obj = try? JSONSerialization.jsonObject(with: body) as? JSON,
            let logged = obj["loggedIn"] as? Bool
          {
            report["authentication"] = logged ? "logged-in" : "not-logged-in"
          } else if agent == .codex {
            if status == 0 {
              report["authentication"] = "logged-in"
            } else if p.lastDiagnostic == Diagnostic.notLoggedIn {
              report["authentication"] = "not-logged-in"
            }
          }
        }
      }
    } catch {
      if report["protocol"] == "ready" {
        report["authentication"] = "unverified"
      } else {
        report["error"] = error.localizedDescription
      }
    }
    return report
  }

  /// An explicitly requested live probe. Keep its cwd empty and do not add a
  /// diagnostic conversation, model replies or credentials to the user's history.
  public func testModel() throws -> String {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    if agent.isCustomACP { throw LoomError("此 ACP 启动器只允许在明确授权的 Chat 回合中测试模型。") }
    let c = Conversation(
      id: UUID().uuidString, title: "", kind: .chat, project: nil, agent: agent, model: model,
      native: nil)
    let prompt = "Reply only with OK. Do not use any tools."
    var received = false
    var reportedModel = model
    _ = try AgentCall(
      c: c, snapshot: environment, executable: executable(), directory: dir, prompt: prompt,
      replayPrompt: { prompt },
      access: .read, resume: nil, cancellation: Cancellation(),
      deadline: ProcessInfo.processInfo.systemUptime + 60,
      acpLauncher: acp, tick: {},
      publish: {
        if case .model(let name) = $0, name.utf8.count <= 160,
          name.rangeOfCharacter(from: .controlCharacters) == nil
        {
          reportedModel = name
        }
        if case .text(let t) = $0, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          received = true
        }
      }
    ).execute()
    guard received else { throw LoomError("Model returned no text") }
    return reportedModel ?? "CLI 默认模型（CLI 未返回名称）"
  }
}
