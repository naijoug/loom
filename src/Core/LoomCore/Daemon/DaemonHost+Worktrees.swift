import Foundation

/// loomd's `worktree.*` methods and their client side. Git can take minutes on a large
/// repository, so none of them holds the command lock while it runs.
extension DaemonHost {
  func dispatchWorktree(_ method: String, _ p: Fields, env: LaunchEnvironment?) throws -> Any? {
    switch method {
    case "worktree.list":
      return try wireValue(db.worktrees(p.field("project"), details: p["details"] == "1"))
    case "worktree.branches":
      return try db.worktreeBranches(p.field("project"))
    case "worktree.create":
      return try worktreeMutation(method, p, env: env) { id, environment in
        let name = try p.field("name")
        let branch: WorktreeBranch = p["existing"] == "1"
          ? .existing(try p.field("branch")) : .new(try p.field("branch"), base: p["base"])
        return try self.db.createWorktree(id, name: name, branch: branch, environment: environment)
      }
    case "worktree.open":
      return try worktreeMutation(method, p, env: env) { id, _ in
        try self.db.openWorktree(id, path: p.field("path"))
      }
    case "worktree.remove":
      return try worktreeMutation(method, p, env: env) { id, environment in
        try self.requireIdle(id, "移除")
        return try self.db.removeWorktree(
          id, force: p["force"] == "1", deleteBranch: p["deleteBranch"] == "1", environment: environment)
      }
    case "worktree.restore":
      return try worktreeMutation(method, p, env: env) { id, environment in
        try self.db.restoreWorktree(id, environment: environment)
      }
    case "worktree.merge":
      return try worktreeMutation(method, p, env: env) { id, environment in
        try self.requireIdle(id, "合并")
        if let target = try self.db.mergeTarget(id).project { try self.requireIdle(target, "合并") }
        return try self.db.mergeWorktree(id, environment: environment)
      }
    default: return nil
    }
  }

  private func worktreeMutation(
    _ method: String, _ p: Fields, env: LaunchEnvironment?,
    _ body: @escaping (String, [String: String]) throws -> some Encodable
  ) throws -> Any {
    let id = try p.field("project")
    let environment = (env ?? latestEnvironment ?? db.environment)
      .forCommands(in: try db.projectDirectory(db.repositoryProject(id)))
    return try unlockedMutation(method, p) { try wireValue(body(id, environment)) }
  }

  /// Nothing may be working in a folder that is about to go away or change underneath it.
  private func requireIdle(_ project: String, _ action: String) throws {
    let running = try !db.rows(
      """
      SELECT 1 FROM turns t JOIN conversations c ON c.id=t.conversation
      WHERE c.project=? AND t.status='running' LIMIT 1
      """, [project]).isEmpty
    if running { throw LoomError("这个目录里还有回合在运行，请等它结束再\(action)。") }
    if commands.withLock({ checks.values.contains { $0.project == project } }) {
      throw LoomError("这个目录里正在运行检查，请等它结束再\(action)。")
    }
    if let path = try db.projects().first(where: { $0.id == project })?.path, terminals.isLive(in: path) { throw LoomError("这个目录里还有打开的终端，请先结束它再\(action)。") }
  }

  /// A mutation, once per request ID, that runs without the command lock. loomd does not
  /// restart until it returns.
  func unlockedMutation(_ method: String, _ p: Fields, _ body: () throws -> Any) throws -> Any {
    let done: Any? = try commands.withLock {
      if restart.closing { throw Restarting() }
      let done = try receipt(method, p)
      if done == nil { commits += 1 }
      return done
    }
    if let done { return done }
    defer { commands.withLock { commits -= 1 } }
    let result = try body()
    try commands.withLock { try remember(method, p, result) }
    return result
  }
}

extension DaemonClient {
  private static let worktrees: Set<String> = ["worktrees"]
  /// Every checkout of the project's repository, the original first.
  public func worktrees(_ project: String, details: Bool = false) throws -> [WorktreeInfo] {
    try rpc(
      "worktree.list", ["project": project, "details": details ? "1" : "0"], requiring: Self.worktrees)
  }
  /// Local branches, the most recently used first.
  public func branches(_ project: String) throws -> [String] {
    try rpc("worktree.branches", ["project": project], requiring: Self.worktrees)
  }
  public func createWorktree(
    _ project: String, name: String, branch: WorktreeBranch, request: String = UUID().uuidString
  ) throws -> Project {
    var p = ["project": project, "name": name, "request": request]
    switch branch {
    case .new(let name, let base):
      p["branch"] = name
      p["base"] = base
    case .existing(let name):
      p["branch"] = name
      p["existing"] = "1"
    }
    return try rpc("worktree.create", p, env: environment, requiring: Self.worktrees)
  }
  public func openWorktree(
    _ project: String, path: String, request: String = UUID().uuidString
  ) throws -> Project {
    try rpc(
      "worktree.open", ["project": project, "path": path, "request": request], env: environment,
      requiring: Self.worktrees)
  }
  @discardableResult
  public func removeWorktree(
    _ project: String, force: Bool = false, deleteBranch: Bool = false, request: String = UUID().uuidString
  ) throws -> Project {
    try rpc(
      "worktree.remove",
      ["project": project, "force": force ? "1" : "0", "deleteBranch": deleteBranch ? "1" : "0",
        "request": request], env: environment, requiring: Self.worktrees)
  }
  @discardableResult
  public func restoreWorktree(_ project: String, request: String = UUID().uuidString) throws -> Project {
    try rpc(
      "worktree.restore", ["project": project, "request": request], env: environment,
      requiring: Self.worktrees)
  }
  public func mergeWorktree(
    _ project: String, request: String = UUID().uuidString
  ) throws -> WorktreeMerge {
    try rpc(
      "worktree.merge", ["project": project, "request": request], env: environment,
      requiring: Self.worktrees)
  }
}
