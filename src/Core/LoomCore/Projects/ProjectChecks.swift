import Foundation

/// The commands that show whether a project still works (build, test, lint), their saved
/// settings and the record of each run. The user enters or accepts every command; Loom never
/// takes one from the repository by itself. Running them is DaemonHost+Checks.

public struct ProjectCheck: Codable, Equatable, Sendable {
  public var name, command: String
  public init(name: String, command: String) {
    self.name = name
    self.command = command
  }
}

public struct ProjectCheckSettings: Codable, Equatable, Sendable {
  public var checks: [ProjectCheck]
  /// After a turn changed files, run the checks and hand a failure back to the agent.
  public var auto: Bool
  /// How many times in a row Loom may ask the agent to fix a failure.
  public var rounds: Int
  /// Commands that would fit this project, for the user to accept. Not saved.
  public var suggestions: [ProjectCheck]? = nil
  public init(checks: [ProjectCheck] = [], auto: Bool = false, rounds: Int = 3) {
    self.checks = checks
    self.auto = auto
    self.rounds = rounds
  }
}

public struct CheckRun: Codable, Equatable, Sendable, Identifiable {
  public struct Step: Codable, Equatable, Sendable {
    public var name, command: String
    /// `waiting`, `running`, `passed`, `failed`, `timedOut`, `stopped` or `skipped`.
    public var state: String
    public var exit: Int?
    public var seconds: Double?
    /// The end of the combined output.
    public var output: String
  }
  public let id, project: String
  public let conversation, turn: String?
  /// `running`, `passed`, `failed` or `stopped`.
  public var state: String
  /// Loom started it after a turn, rather than the user.
  public let auto: Bool
  public var steps: [Step]
  public let started: Double
  public var finished: Double?
  /// Why the automatic loop did or did not continue.
  public var note: String?
  public var failure: Step? { steps.first { ["failed", "timedOut"].contains($0.state) } }
}

public enum ProjectCheckRules {
  public static let maximumRounds = 10
  static let fixPrefix = "check-fix:"
  static let outputLimit = 48_000

  static func validate(_ s: ProjectCheckSettings) throws -> ProjectCheckSettings {
    var clean = ProjectCheckSettings(checks: [], auto: s.auto, rounds: min(max(s.rounds, 1), maximumRounds))
    for check in s.checks {
      let command = check.command.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !command.isEmpty else { continue }
      let name = check.name.trimmingCharacters(in: .whitespacesAndNewlines)
      guard command.utf8.count <= 4096, name.utf8.count <= 200, !(command + name).contains("\0") else {
        throw LoomError("检查命令过长或无效。")
      }
      clean.checks.append(.init(name: name.isEmpty ? String(command.prefix(40)) : name, command: command))
    }
    guard clean.checks.count <= 12 else { throw LoomError("最多 12 条检查。") }
    if clean.checks.isEmpty { clean.auto = false }
    return clean
  }

  /// Consecutive automatic fixes that led to a turn: 0 for a message the user sent.
  static func round(of request: String) -> Int {
    guard request.hasPrefix(fixPrefix) else { return 0 }
    return Int(request.dropFirst(fixPrefix.count).prefix { $0 != ":" }) ?? 0
  }

  /// What the agent is asked after a failed check; also what 交给 Agent puts in the composer.
  public static func fixPrompt(_ step: CheckRun.Step) -> String {
    let result = step.state == "timedOut" ? "超时未结束" : "失败，退出码 \(step.exit ?? 1)"
    // A fence longer than any in the output keeps the output one block.
    let longest = step.output.split(whereSeparator: { $0 != "`" }).map(\.count).max() ?? 0
    let fence = String(repeating: "`", count: max(3, longest + 1))
    return """
      项目检查「\(step.name)」\(result)。请找出原因并修复代码；不要跳过、删除或放宽检查本身。如果失败与刚才的改动无关，请说明原因，不要改动其他内容。

      命令：
      \(fence)
      \(step.command)
      \(fence)

      输出（末尾部分）：
      \(fence)
      \(LoomTools.clip(step.output, limit: 12_000))
      \(fence)
      """
  }

  /// Commands suggested by the files in the project root.
  static func suggest(_ root: URL) -> [ProjectCheck] {
    func has(_ name: String) -> Bool {
      FileManager.default.fileExists(atPath: root.appendingPathComponent(name).path)
    }
    var found = [ProjectCheck]()
    if has("Package.swift") {
      found += [.init(name: "构建", command: "swift build"), .init(name: "测试", command: "swift test")]
    }
    if let data = try? Data(contentsOf: root.appendingPathComponent("package.json")),
      let package = try? JSONSerialization.jsonObject(with: data) as? JSON,
      let scripts = package["scripts"] as? JSON
    {
      let tool = has("pnpm-lock.yaml") ? "pnpm" : has("yarn.lock") ? "yarn"
        : has("bun.lockb") || has("bun.lock") ? "bun" : "npm"
      for (script, name) in [
        ("typecheck", "类型检查"), ("lint", "代码检查"), ("build", "构建"), ("test", "测试"),
      ] where scripts[script] != nil {
        found.append(.init(name: name, command: "\(tool) run \(script)"))
      }
    }
    if has("Cargo.toml") {
      found += [.init(name: "构建", command: "cargo check"), .init(name: "测试", command: "cargo test")]
    }
    if has("go.mod") {
      found += [.init(name: "静态检查", command: "go vet ./..."), .init(name: "测试", command: "go test ./...")]
    }
    if has("pytest.ini") || has("conftest.py") || (has("pyproject.toml") && has("tests")) {
      found.append(.init(name: "测试", command: "python3 -m pytest"))
    }
    if found.isEmpty, let makefile = try? String(
      contentsOf: root.appendingPathComponent("Makefile"), encoding: .utf8)
    {
      for (target, name) in [("check", "检查"), ("test", "测试")]
      where makefile.range(of: "(?m)^\(target)\\s*:", options: .regularExpression) != nil {
        found.append(.init(name: name, command: "make \(target)"))
      }
    }
    return found
  }
}

extension Store {
  func migrateProjectChecks() throws {
    try rows(
      """
      CREATE TABLE IF NOT EXISTS project_checks(project TEXT PRIMARY KEY REFERENCES projects(id),
        checks TEXT NOT NULL, auto INTEGER NOT NULL DEFAULT 0, rounds INTEGER NOT NULL DEFAULT 3)
      """)
    // Not a foreign key to turns: a run may belong to the project alone.
    try rows(
      """
      CREATE TABLE IF NOT EXISTS check_runs(id TEXT PRIMARY KEY, project TEXT NOT NULL REFERENCES projects(id),
        conversation TEXT, turn TEXT, state TEXT NOT NULL, started REAL NOT NULL, run TEXT NOT NULL)
      """)
    try rows("CREATE INDEX IF NOT EXISTS check_runs_by_conversation ON check_runs(conversation)")
  }

  /// A worktree uses the checks of the project it came from.
  func checkSettings(_ project: String) throws -> ProjectCheckSettings {
    let project = try repositoryProject(project)
    guard let r = try rows("SELECT checks,auto,rounds FROM project_checks WHERE project=?", [project]).first
    else { return ProjectCheckSettings() }
    return ProjectCheckSettings(
      checks: try JSONDecoder().decode([ProjectCheck].self, from: Data((r[0] ?? "[]").utf8)),
      auto: r[1] == "1", rounds: r[2].flatMap(Int.init) ?? 3)
  }

  func saveCheckSettings(_ project: String, _ settings: ProjectCheckSettings) throws -> ProjectCheckSettings {
    let project = try repositoryProject(project)
    _ = try projectDirectory(project)
    let clean = try ProjectCheckRules.validate(settings)
    try rows(
      """
      INSERT INTO project_checks VALUES(?,?,?,?) ON CONFLICT(project) DO UPDATE SET
        checks=excluded.checks,auto=excluded.auto,rounds=excluded.rounds
      """,
      [project, String(decoding: try JSONEncoder().encode(clean.checks), as: UTF8.self),
        clean.auto ? "1" : "0", String(clean.rounds)])
    return clean
  }

  func saveCheckRun(_ run: CheckRun) throws {
    try rows(
      """
      INSERT INTO check_runs VALUES(?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET
        state=excluded.state,run=excluded.run
      """,
      [run.id, run.project, run.conversation, run.turn, run.state, String(run.started),
        String(decoding: try JSONEncoder().encode(run), as: UTF8.self)])
    try rows(
      """
      DELETE FROM check_runs WHERE project=? AND state<>'running' AND rowid NOT IN
        (SELECT rowid FROM check_runs WHERE project=? ORDER BY rowid DESC LIMIT 200)
      """, [run.project, run.project])
  }

  private func decodeCheckRun(_ row: [String?]) throws -> CheckRun {
    try JSONDecoder().decode(CheckRun.self, from: Data((row[0] ?? "").utf8))
  }
  func checkRun(_ id: String) throws -> CheckRun {
    guard let row = try rows("SELECT run FROM check_runs WHERE id=?", [id]).first else {
      throw LoomError("Unknown check run")
    }
    return try decodeCheckRun(row)
  }
  /// The latest run for each turn of a conversation, without the output of steps that passed.
  func checkRuns(conversation: String) throws -> [CheckRun] {
    try rows(
      """
      SELECT run FROM check_runs WHERE rowid IN
        (SELECT MAX(rowid) FROM check_runs WHERE conversation=? GROUP BY turn) ORDER BY rowid
      """, [conversation]
    ).map { row in
      var run = try decodeCheckRun(row)
      for i in run.steps.indices {
        run.steps[i].output = run.steps[i].state == "passed" ? "" : LoomTools.clip(run.steps[i].output, limit: 4000)
      }
      return run
    }
  }
  /// The newest run of a project, whichever conversation started it.
  func latestCheckRun(project: String) throws -> CheckRun? {
    try rows("SELECT run FROM check_runs WHERE project=? ORDER BY rowid DESC LIMIT 1", [project])
      .first.map(decodeCheckRun)
  }

  /// Commands do not survive loomd, so a run still marked running was cut off.
  func reconcileCheckRuns() throws {
    for row in try rows("SELECT run FROM check_runs WHERE state='running'") {
      var run = try decodeCheckRun(row)
      run.state = "stopped"
      run.note = "后台服务退出，检查已中断"
      for i in run.steps.indices where ["running", "waiting"].contains(run.steps[i].state) {
        run.steps[i].state = run.steps[i].state == "running" ? "stopped" : "skipped"
      }
      try saveCheckRun(run)
    }
  }
}
