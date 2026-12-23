import Darwin
import Foundation
import LoomSystem

/// Terminal input and scrollback are deliberately memory-only. The admission
/// receipt survives daemon death so reconnecting cannot launch a second TUI.
final class NativeTerminals {
  private let endpoint: String
  private let db: Store
  private let lock = NSLock()
  private var sessions = [String: TerminalSession]()
  private var order = [String]()
  init(db: Store, endpoint: String) throws {
    self.endpoint = endpoint
    self.db = db
    try db.rows(
      """
      CREATE TABLE IF NOT EXISTS terminal_launches(
        id TEXT PRIMARY KEY, run TEXT NOT NULL, agent TEXT NOT NULL, project TEXT, login INTEGER NOT NULL,
        outcome TEXT NOT NULL DEFAULT 'running', detachedAt TEXT)
      """)
    try db.rows("UPDATE terminal_launches SET outcome='interrupted' WHERE outcome='running'")
    try db.rows("CREATE TABLE IF NOT EXISTS terminal_hooks(agent TEXT PRIMARY KEY)")
  }

  /// Terminals whose process is still running.
  func liveCount() -> Int {
    lock.withLock { sessions.values.filter { $0.describe().exitCode == nil }.count }
  }

  /// A terminal is still running in this folder or below it.
  func isLive(in path: String) -> Bool {
    lock.withLock {
      sessions.values.map { $0.describe() }.contains {
        $0.exitCode == nil && ($0.directory == path || $0.directory.hasPrefix(path + "/"))
      }
    }
  }

  private func session(_ id: String) throws -> TerminalSession {
    try lock.withLock {
      guard let s = sessions[id] else { throw LoomError("此终端已结束，后台服务没有可接续的输出。") }
      return s
    }
  }
  private func hookEnabled() throws -> Bool {
    try !db.rows("SELECT 1 FROM terminal_hooks WHERE agent='claude'").isEmpty
  }
  private func create(_ p: Fields, environment: LaunchEnvironment?) throws -> TerminalInfo {
    let id = try p.field("id")
    guard UUID(uuidString: id)?.uuidString.lowercased() == id.lowercased(),
      let agent = Agent(rawValue: try p.field("agent"))
    else {
      throw LoomError("Invalid terminal request")
    }
    guard !agent.isCustomACP else { throw LoomError("ACP 启动器仅支持结构化会话。") }
    let login = p["login"] == "1"
    let project = p["project"]
    if let prior = try db.rows(
      "SELECT agent, project, login FROM terminal_launches WHERE id=?", [id]
    ).first {
      guard prior == [agent.rawValue, project, login ? "1" : "0"] else {
        throw LoomError("Conflicting terminal request")
      }
      guard let s = sessions[id] else { throw LoomError("此终端已结束。请新建终端。") }
      return s.describe()
    }
    let config = try db.agentSettings(agent, snapshot: environment)
    let binary = try config.executable()
    var evicted: Int?
    if order.count >= 16 {
      guard let index = order.firstIndex(where: { sessions[$0]?.describe().exitCode != nil }) else {
        throw LoomError("已有 16 个活动终端，请先结束一个。")
      }
      evicted = index
    }
    let cwd: URL
    if let project {
      guard let path = try db.projects().first(where: { $0.id == project })?.path else {
        throw LoomError("Unknown terminal project")
      }
      cwd = URL(fileURLWithPath: path)
      guard cwd.resolvingSymlinksInPath().standardizedFileURL.path == path else {
        throw LoomError("Project path changed")
      }
    } else {
      cwd = db.root.appendingPathComponent("terminal-workspaces/" + id, isDirectory: true)
    }
    let run = UUID().uuidString
    var args = [String]()
    if login { args = agent == .codex ? ["login"] : ["auth", "login"] }
    if agent == .codex && !login { args.append("--no-daemon") }
    // OpenCode's standalone mode keeps this terminal's backend in its own process tree.
    if agent == .opencode { args.insert("--standalone", at: 0) }
    var key: String?
    if agent == .claude && !login, try hookEnabled() {
      let token = UUID().uuidString
      key = token
      var hooks = [String: Any]()
      for (event, state) in [
        ("UserPromptSubmit", "working"), ("PermissionRequest", "blocked"), ("Stop", "done"),
      ] {
        // Claude may run hooks outside the controlling tty. A short-lived
        // helper sends only status over this profile's existing local socket.
        let helper = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
        let quoted = "'" + helper.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let cmd = "exec " + quoted + " --loom-terminal-report " + state
        hooks[event] = [["hooks": [["type": "command", "command": cmd, "timeout": 3]]]]
      }
      args += [
        "--settings",
        String(
          decoding: try JSONSerialization.data(withJSONObject: ["hooks": hooks]), as: UTF8.self),
      ]
    }
    var env = try config.environment.child(agent, executable: binary, cwd: cwd, login: login)
    env["TERM"] = "xterm-256color"
    env["COLORTERM"] = "truecolor"
    env["TERM_PROGRAM"] = "Loom"
    if let key {
      env["LOOM_TERMINAL_SOCKET"] = endpoint
      env["LOOM_TERMINAL_ID"] = id
      env["LOOM_TERMINAL_RUN"] = run
      env["LOOM_TERMINAL_HOOK_KEY"] = key
    }
    let info = TerminalInfo(
      id: id, run: run, agent: agent.rawValue, directory: cwd.path, login: login, status: "unknown",
      exitCode: nil, attached: false)
    if project == nil { try DaemonProfile.privateDirectory(cwd) }
    try db.rows(
      "INSERT INTO terminal_launches(id,run,agent,project,login) VALUES(?,?,?,?,?)",
      [id, run, agent.rawValue, project, login ? "1" : "0"])
    do {
      let s = try TerminalSession(
        info: info, executable: binary, arguments: args, env: env, hookKey: key,
        onDetach: { [db] in
          _ = try? db.rows(
            "UPDATE terminal_launches SET detachedAt=CURRENT_TIMESTAMP WHERE id=?", [id])
        }
      ) { [db] code in
        _ = try? db.rows("UPDATE terminal_launches SET outcome=? WHERE id=?", [String(code), id])
      }
      if let evicted { sessions.removeValue(forKey: order.remove(at: evicted)) }
      sessions[id] = s
      order.append(id)
      return info
    } catch {
      try db.rows("UPDATE terminal_launches SET outcome='failed' WHERE id=?", [id])
      throw error
    }
  }

  func dispatch(_ method: String, _ p: Fields, environment: LaunchEnvironment?) throws -> Any {
    switch method {
    case "terminal.new":
      return try lock.withLock { try wireValue(create(p, environment: environment)) }
    case "terminal.list":
      return try lock.withLock {
        try wireValue(order.reversed().compactMap { sessions[$0]?.describe() })
      }
    case "terminal.hook.get": return try hookEnabled()
    case "terminal.hook.set":
      guard ["0", "1"].contains(p["enabled"] ?? "") else {
        throw LoomError("Invalid terminal hook setting")
      }
      return try lock.withLock {
        if p["enabled"] == "1" {
          try db.rows("INSERT OR IGNORE INTO terminal_hooks VALUES('claude')")
        } else {
          try db.rows("DELETE FROM terminal_hooks WHERE agent='claude'")
          for s in sessions.values { s.revokeHook() }
        }
        return true
      }
    default: break
    }
    let id = try p.field("id")
    let s = try session(id)
    if method == "terminal.hook.report" {
      return try s.reportHook(run: p.field("run"), key: p.field("key"), state: p.field("state"))
    }
    if method == "terminal.stop" {
      s.stop()
      return true
    }
    let token = try p.field("attachment")
    switch method {
    case "terminal.attach": return try s.attach(token)
    case "terminal.detach":
      if s.detach(token) {
        try db.rows("UPDATE terminal_launches SET detachedAt=CURRENT_TIMESTAMP WHERE id=?", [id])
      }
    case "terminal.read":
      guard let offset = Int(try p.field("offset")) else {
        throw LoomError("Invalid terminal offset")
      }
      return try wireValue(s.read(token, offset: offset))
    case "terminal.input":
      guard let offset = Int(try p.field("offset")),
        let data = Data(base64Encoded: try p.field("data"))
      else { throw LoomError("Invalid terminal input") }
      try s.input(token, offset: offset, data: data)
    case "terminal.resize":
      guard let cols = Int(try p.field("columns")), let rows = Int(try p.field("rows")) else {
        throw LoomError("Invalid terminal size")
      }
      try s.resize(token, columns: cols, rows: rows)
    default: throw LoomError("Unknown terminal command")
    }
    return true
  }
}

// Hook notifications are best effort. Never start a daemon, log provider
// payloads, or return a permission decision from the hook process.
func terminalHookIfRequested() {
  let args = CommandLine.arguments
  guard args.count == 3, args[1] == "--loom-terminal-report" else { return }
  let env = ProcessInfo.processInfo.environment
  if let endpoint = env["LOOM_TERMINAL_SOCKET"], let id = env["LOOM_TERMINAL_ID"],
    let run = env["LOOM_TERMINAL_RUN"], let key = env["LOOM_TERMINAL_HOOK_KEY"]
  {
    let fd = loom_socket_connect(endpoint)
    if fd >= 0 {
      let socket = LocalSocket(fd)
      var limit = timeval(tv_sec: 1, tv_usec: 0)
      for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
        _ = setsockopt(fd, SOL_SOCKET, option, &limit, socklen_t(MemoryLayout<timeval>.size))
      }
      if (try? socket.call("hello", params: ["major": "1", "frameLimit": String(wireLimit)])) != nil
      {
        _ = try? socket.call(
          "terminal.hook.report", params: ["id": id, "run": run, "key": key, "state": args[2]])
      }
    }
  }
  exit(0)
}

extension DaemonClient {
  public func terminals() throws -> [TerminalInfo] { try rpc("terminal.list") }
  public func newTerminal(
    agent: Agent, project: String?, login: Bool = false, request: String = UUID().uuidString
  ) throws
    -> TerminalInfo
  {
    var p = ["id": request, "agent": agent.rawValue, "login": login ? "1" : "0"]
    p["project"] = project
    return try rpc("terminal.new", p, env: environment)
  }
  public func attachTerminal(_ id: String, token: String) throws -> Int {
    try rpc("terminal.attach", ["id": id, "attachment": token])
  }
  public func detachTerminal(_ id: String, token: String) throws {
    let _: Bool = try rpc("terminal.detach", ["id": id, "attachment": token])
  }
  public func terminalOutput(_ id: String, token: String, offset: Int) throws -> TerminalOutput {
    try rpc("terminal.read", ["id": id, "attachment": token, "offset": String(offset)])
  }
  public func terminalInput(_ id: String, token: String, offset: Int, data: Data) throws {
    let _: Bool = try rpc(
      "terminal.input",
      ["id": id, "attachment": token, "offset": String(offset), "data": data.base64EncodedString()])
  }
  public func resizeTerminal(_ id: String, token: String, columns: Int, rows: Int) throws {
    let _: Bool = try rpc(
      "terminal.resize",
      ["id": id, "attachment": token, "columns": String(columns), "rows": String(rows)])
  }
  public func stopTerminal(_ id: String) throws {
    let _: Bool = try rpc("terminal.stop", ["id": id])
  }
  public func terminalHookEnabled() throws -> Bool { try rpc("terminal.hook.get") }
  public func setTerminalHook(_ enabled: Bool) throws {
    let _: Bool = try rpc("terminal.hook.set", ["enabled": enabled ? "1" : "0"])
  }
}
