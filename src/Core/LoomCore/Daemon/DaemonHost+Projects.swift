import Foundation

/// loomd's methods for reviewing and landing an agent's work: undo a turn, show and commit the
/// project's uncommitted changes, and configure and run its checks (see DaemonHost+Checks).
extension DaemonHost {
  /// Nil when the method is not one of these. Each case takes `commands` only as long as it
  /// must: git and checks can run for minutes, and approvals wait on the same lock.
  func dispatchProject(_ method: String, _ p: Fields, env: LaunchEnvironment?) throws -> Any? {
    switch method {
    case "project.changes":
      return try wireValue(
        ProjectGit(db.projectDirectory(p.field("project"))).changes(path: p["path"]))
    case "project.checks":
      let project = try p.field("project")
      var settings = try db.checkSettings(project)
      let used = Set(settings.checks.map(\.command))
      settings.suggestions = ProjectCheckRules.suggest(try db.projectDirectory(project))
        .filter { !used.contains($0.command) }
      return try wireValue(settings)
    case "check.list":
      return try wireValue(db.checkRuns(conversation: p.field("conversation")).map { live.run($0.id) ?? $0 })
    case "check.latest":
      return try wireValue(
        [db.latestCheckRun(project: p.field("project"))].compactMap { $0 }.map { live.run($0.id) ?? $0 })
    case "check.get":
      let id = try p.field("id")
      return try wireValue(live.run(id) ?? db.checkRun(id))
    case "check.stop":
      let id = try p.field("id")
      return commands.withLock { () -> Bool in
        checks[id]?.cancellation.cancel()
        return checks[id] != nil
      }
    case "project.checks.save":
      return try mutate(method, p) {
        let settings = try JSONDecoder().decode(
          ProjectCheckSettings.self, from: Data(p.field("settings").utf8))
        return try wireValue(db.saveCheckSettings(p.field("project"), settings))
      }
    case "check.start":
      return try mutate(method, p) {
        var project = p["project"]
        if let id = p["conversation"] { project = try db.conversation(id).project }
        guard let project else { throw LoomError("这个对话没有项目。") }
        return try wireValue(startChecks(
          project: project, conversation: p["conversation"], turn: p["turn"], fix: nil, env: env))
      }
    case "turn.revert":
      return try mutate(method, p) {
        let id = try p.field("id")
        guard let conversation = try db.rows("SELECT conversation FROM turns WHERE id=?", [id]).first?[0]
        else { throw LoomError("Unknown run") }
        guard try !db.projectBusy(db.conversation(conversation)) else {
          throw LoomError("这个项目里还有回合在运行，请等它结束再撤销。")
        }
        let paths = try p["paths"].map { try JSONDecoder().decode(Set<String>.self, from: Data($0.utf8)) }
        return try wireValue(db.revertTurn(id, paths: paths, redo: p["redo"] == "1"))
      }
    case "project.commit":
      let done: Any? = try commands.withLock {
        if restart.closing { throw Restarting() }
        let done = try receipt(method, p)
        if done == nil { commits += 1 }
        return done
      }
      if let done { return done }
      defer { commands.withLock { commits -= 1 } }
      let directory = try db.projectDirectory(p.field("project"))
      let paths = try JSONDecoder().decode([String].self, from: Data(p.field("paths").utf8))
      let result = try wireValue(
        ProjectGit(directory).commit(
          message: p.field("message"), paths: paths,
          environment: (env ?? latestEnvironment ?? db.environment).forCommands(in: directory)))
      try commands.withLock { try remember(method, p, result) }
      return result
    default: return nil
    }
  }

  /// A mutation that manages its own transactions, once per request ID.
  private func mutate(_ method: String, _ p: Fields, _ body: () throws -> Any) throws -> Any {
    try commands.withLock {
      if restart.closing { throw Restarting() }
      if let done = try receipt(method, p) { return done }
      let result = try body()
      try remember(method, p, result)
      return result
    }
  }
}

extension LaunchEnvironment {
  /// The user's login environment without provider credentials, for commands the user configured.
  func forCommands(in directory: URL) -> [String: String] {
    var env = values.filter { Self.general.contains($0.key) }
    env["PATH"] = searchDirectories.joined(separator: ":")
    env["PWD"] = directory.path
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_EDITOR"] = "true"
    return env
  }
}

extension DaemonClient {
  /// Restores the files a turn changed, or with `redo` puts the turn's version back.
  public func revert(
    _ turn: String, paths: [String]? = nil, redo: Bool = false, request: String = UUID().uuidString
  ) throws -> TurnRevert {
    var p = ["id": turn, "request": request]
    if let paths { p["paths"] = String(decoding: try JSONEncoder().encode(paths), as: UTF8.self) }
    if redo { p["redo"] = "1" }
    return try rpc("turn.revert", p, requiring: ["revert"])
  }
  public func projectChanges(_ project: String, path: String? = nil) throws -> ProjectChanges {
    var p = ["project": project]
    p["path"] = path
    return try rpc("project.changes", p, requiring: ["projectChanges"])
  }
  public func commit(
    _ project: String, message: String, paths: [String], request: String = UUID().uuidString
  ) throws -> ProjectCommit {
    try rpc(
      "project.commit",
      ["project": project, "message": message, "request": request,
        "paths": String(decoding: try JSONEncoder().encode(paths), as: UTF8.self)],
      env: environment, requiring: ["projectChanges"])
  }
  private static let checks: Set<String> = ["projectChecks"]
  public func checkSettings(_ project: String) throws -> ProjectCheckSettings {
    try rpc("project.checks", ["project": project], requiring: Self.checks)
  }
  @discardableResult
  public func saveCheckSettings(_ project: String, _ settings: ProjectCheckSettings) throws
    -> ProjectCheckSettings
  {
    try rpc(
      "project.checks.save",
      ["project": project, "request": UUID().uuidString,
        "settings": String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)],
      requiring: Self.checks)
  }
  /// The latest check run of each turn in a conversation.
  public func checkRuns(_ conversation: String) throws -> [CheckRun] {
    try rpc("check.list", ["conversation": conversation], requiring: Self.checks)
  }
  public func latestCheckRun(project: String) throws -> CheckRun? {
    let runs: [CheckRun] = try rpc("check.latest", ["project": project], requiring: Self.checks)
    return runs.first
  }
  public func checkRun(_ id: String) throws -> CheckRun {
    try rpc("check.get", ["id": id], requiring: Self.checks)
  }
  public func startChecks(
    project: String, conversation: String? = nil, turn: String? = nil, request: String = UUID().uuidString
  ) throws -> CheckRun {
    var p = ["project": project, "request": request]
    p["conversation"] = conversation
    p["turn"] = turn
    return try rpc("check.start", p, env: environment, requiring: Self.checks)
  }
  public func stopChecks(_ id: String) throws {
    let _: Bool = try rpc("check.stop", ["id": id], requiring: Self.checks)
  }
}
