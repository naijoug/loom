import Darwin
import Foundation
import LoomSystem

// SQLite-backed store of a profile: schema and migrations, projects, conversations, turn
// history and per-conversation leases. Feature areas extend Store in their own folders.

final class Lease {
  let descriptor: Int32
  /// Throws `busy` when another process holds the lock, or blocks until it is free.
  init(
    _ url: URL, busy: String = "This conversation already has an active run", wait: Bool = false
  ) throws {
    descriptor = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard descriptor >= 0 else { throw LoomError("Cannot open run lock") }
    var locked = flock(descriptor, LOCK_EX | (wait ? 0 : LOCK_NB))
    while locked != 0, errno == EINTR { locked = flock(descriptor, LOCK_EX | (wait ? 0 : LOCK_NB)) }
    guard locked == 0 else {
      close(descriptor)
      throw LoomError(busy)
    }
  }
  deinit { close(descriptor) }
}

public final class Store {
  let runtime = AgentRuntime()
  let modelWindows = ModelWindowCache()
  private var launchEnvironment = LaunchEnvironment.fast
  public func useEnvironment(_ environment: LaunchEnvironment) {
    mutex.withLock { launchEnvironment = environment }
  }
  var environment: LaunchEnvironment { mutex.withLock { launchEnvironment } }
  public let root: URL
  private let db: OpaquePointer
  private let mutex = NSRecursiveLock()
  let recordsRunJournal: Bool
  public convenience init(root: URL? = nil) throws {
    try self.init(root: root, databaseName: "loom.sqlite")
  }
  init(root custom: URL?, databaseName: String) throws {
    recordsRunJournal = databaseName == "runtime.sqlite"
    let fm = FileManager.default
    let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let env = ProcessInfo.processInfo.environment["LOOM_DATA_DIR"]
    root =
      custom ?? env.map { URL(fileURLWithPath: $0) } ?? base.appendingPathComponent("Loom Native")
    for name in ["", "locks", "workspaces"] {
      try fm.createDirectory(
        at: root.appendingPathComponent(name), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
    }
    var handle: OpaquePointer?
    guard
      sqlite3_open_v2(
        root.appendingPathComponent(databaseName).path, &handle,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
      let handle
    else {
      sqlite3_close(handle)
      throw LoomError("Cannot open Loom database")
    }
    db = handle
    sqlite3_busy_timeout(db, 5000)
    if recordsRunJournal {
      let version = try rows("PRAGMA user_version").first?[0]
      guard version == "0" || version == "2" else {
        throw LoomError("Update Loom to open this runtime profile.")
      }
    }
    // Concurrent first launches can receive SQLITE_BUSY immediately while another
    // connection switches the database into WAL mode, despite the busy timeout.
    let journalDeadline = ProcessInfo.processInfo.systemUptime + 5
    while true {
      do {
        try rows("PRAGMA journal_mode=WAL")
        break
      } catch {
        guard sqlite3_errcode(db) == SQLITE_BUSY,
          ProcessInfo.processInfo.systemUptime < journalDeadline
        else { throw error }
        Thread.sleep(forTimeInterval: 0.03)
      }
    }
    try rows("PRAGMA foreign_keys=ON")
    try rows("CREATE TABLE IF NOT EXISTS projects(id TEXT PRIMARY KEY,path TEXT NOT NULL UNIQUE)")
    try rows(
      "CREATE TABLE IF NOT EXISTS conversations(id TEXT PRIMARY KEY,kind TEXT NOT NULL,title TEXT NOT NULL,project TEXT REFERENCES projects(id),agent TEXT NOT NULL,model TEXT,native TEXT)"
    )
    try rows(
      """
      CREATE TABLE IF NOT EXISTS turns(id TEXT PRIMARY KEY, conversation TEXT NOT NULL REFERENCES conversations(id),
      request TEXT NOT NULL, question TEXT NOT NULL, answer TEXT NOT NULL DEFAULT '', status TEXT NOT NULL,
      detail TEXT NOT NULL DEFAULT '', UNIQUE(conversation,request))
      """)
    try rows(
      """
      CREATE TABLE IF NOT EXISTS turn_attempts(
        turn TEXT PRIMARY KEY REFERENCES turns(id), retryOf TEXT, requestedModel TEXT,
        reportedModel TEXT, modelChanged INTEGER NOT NULL)
      """)
    try rows(
      "CREATE TABLE IF NOT EXISTS events(turn TEXT NOT NULL REFERENCES turns(id),type TEXT NOT NULL,value TEXT NOT NULL)"
    )
    try rows(
      """
      CREATE TABLE IF NOT EXISTS approvals(id TEXT PRIMARY KEY,turn TEXT NOT NULL REFERENCES turns(id),
      attempt TEXT NOT NULL,providerRequest TEXT NOT NULL,tool TEXT NOT NULL,delivery TEXT NOT NULL,decision TEXT,
      UNIQUE(turn,attempt,providerRequest))
      """)
    try rows("CREATE INDEX IF NOT EXISTS events_by_turn ON events(turn)")
    try rows(
      "CREATE TABLE IF NOT EXISTS local_agents(agent TEXT PRIMARY KEY, enabled INTEGER NOT NULL, path TEXT, model TEXT)"
    )
    try rows(
      "CREATE TABLE IF NOT EXISTS acp_agents(id TEXT PRIMARY KEY, launcher TEXT NOT NULL, arguments TEXT NOT NULL, capabilities TEXT NOT NULL)"
    )
    try rows(
      "CREATE TABLE IF NOT EXISTS agent_backends(agent TEXT PRIMARY KEY, backend TEXT NOT NULL)")
    try rows(Self.providerSchema)
    for sql in Self.botSchema { try rows(sql) }
    try migrateResearchRequests()
    try migrateReads()
    try migrateTurnMetrics()
    try migrateTurnQueue()
    try migrateCheckpoints()
    try migrateConversationMeta()
    try migrateProjectChecks()
    try migrateWorktrees()
    try migrateTasks()
    try rows(
      """
      CREATE TABLE IF NOT EXISTS citations(turn TEXT NOT NULL REFERENCES turns(id), path TEXT NOT NULL,
      firstLine TEXT NOT NULL,lastLine TEXT NOT NULL,digest TEXT, PRIMARY KEY(turn,path,firstLine,lastLine))
      """)
    if recordsRunJournal { try installRuntimeJournal() }
  }
  private func migrateResearchRequests() throws {
    func needsMigration() throws -> Bool {
      try rows("SELECT 1 FROM sqlite_master WHERE type='table' AND name='research_requests'")
        .isEmpty
    }
    guard try needsMigration() else { return }
    try transaction {
      guard try needsMigration() else { return }  // Another process may have upgraded first.
      try rows(
        """
        CREATE TABLE research_requests(request TEXT PRIMARY KEY, conversation TEXT NOT NULL UNIQUE
        REFERENCES conversations(id), question TEXT NOT NULL)
        """)
      // Older builds stored the creation key with the first turn. Keep the earliest
      // result if that build already created duplicates. Leave the original reports intact.
      try rows(
        """
        INSERT OR IGNORE INTO research_requests(request,conversation,question)
        SELECT t.request,c.id,t.question FROM conversations c JOIN turns t ON t.rowid=(
          SELECT MIN(rowid) FROM turns WHERE conversation=c.id
        ) WHERE c.kind='research' ORDER BY t.rowid
        """)
    }
  }
  deinit { sqlite3_close(db) }
  public func revision() throws -> String {
    mutex.lock()
    defer { mutex.unlock() }
    let version = try rows("PRAGMA data_version").first?[0] ?? ""
    return version + "-" + String(sqlite3_total_changes64(db))
  }
  public func diagnostics(_ turn: String) throws -> [RunEvent] {
    var events = try rows("SELECT type,value FROM events WHERE turn=? ORDER BY rowid", [turn]).map {
      RunEvent($0[0]!, turn, $0[1]!)
    }
    guard recordsRunJournal else { return events }
    // Tool details live beside the journal in the same order; old runs have none.
    let tools = events.indices.filter { events[$0].type.hasPrefix("tool") }
    let details = try rows(
      "SELECT payload FROM turn_event_details WHERE run=? AND version=1 ORDER BY seq", [turn])
    guard details.count == tools.count else { return events }
    for (index, row) in zip(tools, details) {
      events[index].tool = row[0].flatMap { try? JSONDecoder().decode(ToolEvent.self, from: Data($0.utf8)) }
    }
    return events
  }
  @discardableResult
  func rows(_ sql: String, _ args: [String?] = []) throws -> [[String?]] {
    mutex.lock()
    defer { mutex.unlock() }
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
      throw databaseError()
    }
    defer { sqlite3_finalize(statement) }
    for (index, arg) in args.enumerated() {
      let slot = Int32(index + 1)
      let result =
        arg.map {
          sqlite3_bind_text(
            statement, slot, $0, Int32($0.utf8.count),
            unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        } ?? sqlite3_bind_null(statement, slot)
      guard result == SQLITE_OK else { throw databaseError() }
    }
    var rows = [[String?]]()
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_DONE: return rows
      case SQLITE_ROW:
        rows.append(
          (0..<sqlite3_column_count(statement)).map { i in
            sqlite3_column_text(statement, i).map {
              String(
                decoding: UnsafeBufferPointer(
                  start: $0, count: Int(sqlite3_column_bytes(statement, i))), as: UTF8.self)
            }
          })
      default: throw databaseError()
      }
    }
  }
  private func databaseError() -> LoomError {
    LoomError("Storage: " + String(cString: sqlite3_errmsg(db)))
  }
  @discardableResult func transaction<T>(_ body: () throws -> T) throws -> T {
    mutex.lock()
    defer { mutex.unlock() }
    if sqlite3_get_autocommit(db) == 0 { return try body() }
    try rows("BEGIN IMMEDIATE")
    do {
      let result = try body()
      try rows("COMMIT")
      return result
    } catch {
      _ = try? rows("ROLLBACK")
      throw error
    }
  }
  public func register(_ path: String) throws -> Project {
    let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    var directory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory),
      directory.boolValue
    else {
      throw LoomError("Choose an existing project directory")
    }
    try rows(
      "INSERT INTO projects VALUES(?,?) ON CONFLICT(path) DO NOTHING",
      [UUID().uuidString, url.path])
    guard let p = try projects().first(where: { $0.path == url.path }) else {
      throw databaseError()
    }
    return p
  }
  public func projects() throws -> [Project] {
    try rows(
      """
      SELECT p.id,p.path,w.parent,w.name,w.base,w.removed,w.branch FROM projects p
      LEFT JOIN worktrees w ON w.project=p.id ORDER BY p.path
      """).map { r in
        Project(
          id: r[0]!, path: r[1]!,
          worktree: r[2].map {
            WorktreeLink(parent: $0, name: r[3] ?? "", base: r[4], removed: r[5] == "1",
              gone: r[5] == "1" && r[6] == nil)
          })
      }
  }
  public func create(
    _ kind: Kind, project: String?, agent: Agent, model: String? = nil, title: String? = nil
  ) throws -> Conversation {
    let settings = try agentSettings(agent)
    if kind == .research && agent.isCustomACP {
      throw LoomError("此 ACP 启动器尚未验证只读能力，请选择支持 Research 的 Agent。")
    }
    guard settings.enabled else {
      throw LoomError("\(agent.name) is disabled. Enable it in Agent Settings.")
    }
    let model = model ?? settings.model
    try validateModel(model)
    guard kind != .chat || project != nil else { throw LoomError("Chat requires a project") }
    if let project, !(try projects().contains(where: { $0.id == project })) {
      throw LoomError("Unknown project")
    }
    let id = UUID().uuidString
    try rows(
      "INSERT INTO conversations VALUES(?,?,?,?,?,?,NULL)",
      [id, kind.rawValue, title ?? "", project, agent.rawValue, model])
    return try conversation(id)
  }
  public func researchForRequest(
    _ request: String, question: String, project: String?,
    agent: Agent, model: String?
  ) throws -> Conversation {
    try validateInput(question: question, request: request)
    return try transaction {
      if let row = try rows(
        "SELECT conversation,question FROM research_requests WHERE request=?", [request]
      ).first {
        let c = try conversation(row[0]!)
        guard row[1] == question, c.project == project, c.agent == agent,
          model == nil || c.model == model
        else {
          throw LoomError("Request ID already used for a different research request")
        }
        return c
      }
      let c = try create(.research, project: project, agent: agent, model: model)
      try rows("INSERT INTO research_requests VALUES(?,?,?)", [request, c.id, question])
      return c
    }
  }
  /// `updated` is when the last turn ended, or started while it is still running.
  private static let conversationSelect = """
    SELECT c.id,c.kind,c.title,c.project,c.agent,c.model,c.native,m.pinned,m.archived,
      (SELECT COALESCE(x.finished,x.started) FROM turn_metrics x WHERE x.turn=
        (SELECT id FROM turns WHERE rowid=(SELECT MAX(rowid) FROM turns WHERE conversation=c.id)))
    FROM conversations c LEFT JOIN conversation_meta m ON m.conversation=c.id
    """
  private func decode(_ r: [String?]) throws -> Conversation {
    guard let kind = Kind(rawValue: r[1]!), let agent = Agent(rawValue: r[4]!) else {
      throw LoomError("Unsupported stored conversation")
    }
    return Conversation(
      id: r[0]!, title: r[2]!, kind: kind, project: r[3], agent: agent, model: r[5], native: r[6],
      pinned: r[7] == "1", archived: r[8] == "1", updated: r[9].flatMap(Double.init))
  }
  public func conversations(_ kind: Kind) throws -> [Conversation] {
    try rows(Self.conversationSelect + " WHERE c.kind=? ORDER BY c.rowid DESC", [kind.rawValue])
      .map(decode)
  }
  public func conversation(_ id: String) throws -> Conversation {
    guard
      let row = try rows(Self.conversationSelect + " WHERE c.id=?", [id]).first
    else { throw LoomError("Unknown conversation") }
    return try decode(row)
  }
  func lease(_ c: Conversation) throws -> Lease {
    guard UUID(uuidString: c.id) != nil else { throw LoomError("Invalid conversation ID") }
    return try Lease(root.appendingPathComponent("locks/").appendingPathComponent(c.id))
  }
  func recover(_ id: String) throws {
    try transaction {
      if recordsRunJournal {
        try rows(
          """
          INSERT INTO events SELECT a.turn,'approval',a.id||' · '||a.tool||' · expired'
          FROM approvals a JOIN turns t ON t.id=a.turn
          WHERE t.conversation=? AND t.status='running' AND a.delivery IN ('requested','decided')
          """, [id])
      }
      try rows(
        """
        UPDATE approvals SET delivery='expired' WHERE delivery IN ('requested','decided') AND turn IN
        (SELECT id FROM turns WHERE conversation=? AND status='running')
        """, [id])
      try rows(
        "UPDATE turns SET status='interrupted',detail='Host exited before completion' WHERE conversation=? AND status='running'",
        [id])
    }
  }
  /// Losing an OS lease does not advance SQLite's data_version.
  public func recoverIfAbandoned(_ c: Conversation) throws -> Bool {
    guard let available = try? lease(c) else { return false }
    return try withExtendedLifetime(available) {
      mutex.lock()
      defer { mutex.unlock() }
      try recover(c.id)
      return try rows("SELECT changes()").first?[0] != "0"
    }
  }
  public func history(_ id: String) throws -> [Turn] {
    let c = try conversation(id)
    if !(try rows("SELECT 1 FROM turns WHERE conversation=? AND status='running' LIMIT 1", [id]))
      .isEmpty
    {
      _ = try recoverIfAbandoned(c)
    }
    return try turnSlice(id, offset: 0, limit: -1)
  }

  func turnSlice(
    _ id: String, offset: Int, limit: Int, run: String? = nil, request: String? = nil,
    newest: Bool = false, completedOnly: Bool = false, contextOnly: Bool = false
  ) throws -> [Turn] {
    var filter = "t.conversation=?"
    var args = [id]
    if let run { filter += " AND t.id=?"; args.append(run) }
    if let request { filter += " AND t.request=?"; args.append(request) }
    if completedOnly { filter += " AND t.status='completed'" }
    return try rows(
      """
      SELECT t.id,t.request,t.question,t.answer,t.status,t.detail,
             a.turn,a.retryOf,a.requestedModel,a.reportedModel,a.modelChanged,
             k.files,k.additions,k.deletions,k.overlap,k.undone
      FROM turns t LEFT JOIN turn_attempts a ON a.turn=t.id
      LEFT JOIN checkpoints k ON k.turn=t.id AND k.after IS NOT NULL
      WHERE \(filter) ORDER BY t.rowid \(newest ? "DESC" : "ASC") LIMIT ? OFFSET ?
      """,
      args + [String(limit), String(offset)]
    ).map { r in
      let tools: [String] = contextOnly ? [] : try rows(
        "SELECT value FROM events WHERE turn=? AND type IN ('toolStarted','toolFinished') ORDER BY rowid",
        [r[0]]
      ).compactMap { $0[0] }
      let (metrics, kind) = contextOnly ? (nil, nil) : try metrics(r[0]!)
      return Turn(
        id: r[0]!, request: r[1]!, question: r[2]!, answer: r[3]!, status: r[4]!, detail: r[5]!,
        tools: tools, metrics: metrics, errorKind: kind,
        attempt: r[6] == nil ? nil : TurnAttempt(
          retryOf: r[7], requestedModel: r[8], reportedModel: r[9], modelChanged: r[10] == "1"),
        changes: r[11].flatMap(Int.init).map {
          ChangeSummary(files: $0, additions: r[12].flatMap(Int.init) ?? 0,
            deletions: r[13].flatMap(Int.init) ?? 0, overlap: r[14] == "1",
            undone: r[15].flatMap(Int.init))
        })
    }
  }
  public func directory(_ c: Conversation) throws -> URL {
    if let id = c.project {
      guard let project = try projects().first(where: { $0.id == id }) else {
        throw LoomError("Project unavailable")
      }
      let path = project.path
      if let worktree = project.worktree, !FileManager.default.fileExists(atPath: path) {
        throw LoomError("Worktree「\(worktree.name)」已移除，恢复它之后才能继续这个对话。")
      }
      let url = URL(fileURLWithPath: path)
      var isDirectory: ObjCBool = false
      guard url.resolvingSymlinksInPath().path == path,
        FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
        isDirectory.boolValue
      else { throw LoomError("Project moved or unavailable") }
      return url
    }
    let url = root.appendingPathComponent("workspaces/").appendingPathComponent(c.id)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }
}
