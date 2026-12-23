import Foundation

// The user's own task list: what to do, in which project, and the conversations doing it. A task
// that has a conversation follows it: running is "doing", finished is "review". Only the user
// (or `loom task done`) finishes a task.

public struct PlanTask: Codable, Equatable, Identifiable, Sendable {
  public enum Stage: String, Codable, Sendable, CaseIterable { case todo, doing, review, done }
  public let id: String
  public var title: String
  public var note: String
  /// Never a worktree: a task belongs to the repository, its conversations may be anywhere.
  public var project: String?
  public var stage: Stage
  /// Newest first.
  public var conversations: [String]
  /// What the task came from: `library:<library id>#<feature>` or `doc:<project>:<path>`.
  public var source, sourceTitle: String?
  /// Seconds since 1970.
  public let created, updated: Double
}

/// Changes to a task; nil keeps a value.
public struct PlanTaskChange: Equatable, Sendable {
  public var title, note: String?
  /// "" takes the task out of its project.
  public var project: String?
  public var stage: PlanTask.Stage?
  /// Moves it before every other task.
  public var first = false
  public init(
    title: String? = nil, note: String? = nil, project: String? = nil, stage: PlanTask.Stage? = nil,
    first: Bool = false
  ) {
    self.title = title
    self.note = note
    self.project = project
    self.stage = stage
    self.first = first
  }
}

extension Store {
  func migrateTasks() throws {
    try rows(
      """
      CREATE TABLE IF NOT EXISTS tasks(
        id TEXT PRIMARY KEY, title TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', project TEXT,
        stage TEXT NOT NULL DEFAULT 'todo', source TEXT, sourceTitle TEXT, position REAL NOT NULL,
        created REAL NOT NULL, updated REAL NOT NULL)
      """)
    try rows("CREATE TABLE IF NOT EXISTS task_conversations(conversation TEXT PRIMARY KEY, task TEXT NOT NULL)")
  }

  /// Every task in the user's order.
  public func tasks() throws -> [PlanTask] { try tasks(where: "", []) }

  public func task(_ id: String) throws -> PlanTask {
    guard let task = try tasks(where: "WHERE id=?", [id]).first else { throw LoomError("没有找到这个任务。") }
    return task
  }

  private func tasks(where filter: String, _ args: [String?]) throws -> [PlanTask] {
    var links = [String: [String]](), running = Set<String>(), finished = Set<String>()
    // Any running conversation keeps the task going; a conversation without a turn decides nothing.
    for row in try rows(
      """
      SELECT l.task,l.conversation,(SELECT status FROM turns WHERE conversation=l.conversation ORDER BY rowid DESC LIMIT 1)
      FROM task_conversations l JOIN conversations c ON c.id=l.conversation ORDER BY l.rowid DESC
      """) {
      guard let task = row[0], let conversation = row[1] else { continue }
      links[task, default: []].append(conversation)
      if row[2] == "running" { running.insert(task) } else if row[2] != nil { finished.insert(task) }
    }
    return try rows(
      """
      SELECT id,title,note,project,stage,source,sourceTitle,created,updated FROM tasks \(filter)
      ORDER BY position,rowid
      """, args
    ).map { r in
      let id = r[0]!
      var stage = PlanTask.Stage(rawValue: r[4] ?? "") ?? .todo
      if stage == .doing, !running.contains(id), finished.contains(id) { stage = .review }
      return PlanTask(
        id: id, title: r[1] ?? "", note: r[2] ?? "", project: r[3], stage: stage,
        conversations: links[id] ?? [], source: r[5], sourceTitle: r[6],
        created: Double(r[7] ?? "") ?? 0, updated: Double(r[8] ?? "") ?? 0)
    }
  }

  @discardableResult
  public func addTask(
    _ title: String, note: String = "", project: String? = nil, source: String? = nil, sourceTitle: String? = nil
  ) throws -> PlanTask {
    let id = UUID().uuidString, now = String(Date().timeIntervalSince1970)
    try rows(
      """
      INSERT INTO tasks SELECT ?,?,?,?,'todo',?,?,COALESCE(MAX(position),0)+1,?,? FROM tasks
      """,
      [id, try Self.taskTitle(title), try Self.taskNote(note), try taskProject(project), source, sourceTitle, now, now])
    return try task(id)
  }

  @discardableResult
  public func updateTask(_ id: String, _ change: PlanTaskChange) throws -> PlanTask {
    let old = try task(id)
    func set(_ column: String, _ value: String?) throws {
      try rows("UPDATE tasks SET \(column)=? WHERE id=?", [value, id])
    }
    if let title = change.title { try set("title", Self.taskTitle(title)) }
    if let note = change.note { try set("note", Self.taskNote(note)) }
    if let project = change.project { try set("project", taskProject(project)) }
    // "review" is read off the conversations, so it is stored as doing.
    if let stage = change.stage, stage != old.stage { try set("stage", (stage == .review ? .doing : stage).rawValue) }
    if change.first {
      try rows("UPDATE tasks SET position=(SELECT MIN(position) FROM tasks)-1 WHERE id=?", [id])
    }
    try set("updated", String(Date().timeIntervalSince1970))
    return try task(id)
  }

  /// The conversation now works on this task, and no longer on another one.
  @discardableResult
  public func linkTask(_ id: String, conversation: String) throws -> PlanTask {
    let old = try task(id)
    _ = try self.conversation(conversation)
    try rows("INSERT OR REPLACE INTO task_conversations(conversation,task) VALUES(?,?)", [conversation, id])
    return try updateTask(id, PlanTaskChange(stage: old.stage == .review ? nil : .doing))
  }

  /// The conversation no longer belongs to a task.
  public func unlinkTask(conversation: String) throws {
    try rows("DELETE FROM task_conversations WHERE conversation=?", [conversation])
  }

  /// Removes the task; its conversations stay.
  public func deleteTask(_ id: String) throws {
    _ = try task(id)
    try rows("DELETE FROM task_conversations WHERE task=?", [id])
    try rows("DELETE FROM tasks WHERE id=?", [id])
  }

  private static func taskTitle(_ raw: String) throws -> String {
    let title = raw.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    guard !title.isEmpty, !title.contains("\0") else { throw LoomError("任务标题不能为空。") }
    guard title.count <= 200 else { throw LoomError("任务标题最多 200 个字符，细节可以写在说明里。") }
    return title
  }
  private static func taskNote(_ raw: String) throws -> String {
    let note = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard note.utf8.count <= 64 * 1024, !note.contains("\0") else { throw LoomError("任务说明过长。") }
    return note
  }
  private func taskProject(_ id: String?) throws -> String? {
    guard let id, !id.isEmpty else { return nil }
    guard try !rows("SELECT 1 FROM projects WHERE id=?", [id]).isEmpty else { throw LoomError("没有找到这个项目。") }
    return try repositoryProject(id)
  }
}
