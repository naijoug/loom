import Foundation

// Managing the conversation list: rename, pin, archive, delete and full-text search. Pin and
// archive marks live in `conversation_meta`, so a loomd without this file still opens the profile.

/// One conversation matching a search, with the text around the newest match.
public struct ConversationMatch: Codable, Equatable, Identifiable, Sendable {
  public enum Field: String, Codable, Sendable { case title, question, answer }
  public var id: String { conversation }
  public let conversation: String
  public let kind: Kind
  public let title: String
  public let archived: Bool
  /// Where the snippet comes from; `turn` is nil for a title match.
  public let field: Field
  public let turn: String?
  public let snippet: String
}

extension Store {
  static let titleLimit = 120

  func migrateConversationMeta() throws {
    try rows(
      """
      CREATE TABLE IF NOT EXISTS conversation_meta(
        conversation TEXT PRIMARY KEY REFERENCES conversations(id),
        pinned INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0)
      """)
  }

  @discardableResult
  public func rename(_ id: String, title: String) throws -> Conversation {
    let title = title.split(whereSeparator: \.isNewline).joined(separator: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, !title.contains("\0") else { throw LoomError("标题不能为空。") }
    guard title.count <= Self.titleLimit else {
      throw LoomError("标题最多 \(Self.titleLimit) 个字符。")
    }
    _ = try conversation(id)
    try rows("UPDATE conversations SET title=? WHERE id=?", [title, id])
    return try conversation(id)
  }

  /// Sets the marks that are not nil. Archiving also unpins.
  @discardableResult
  public func mark(_ id: String, pinned: Bool? = nil, archived: Bool? = nil) throws -> Conversation {
    try transaction {
      _ = try conversation(id)
      if archived == true, let bot = try bot(conversation: id) {
        throw LoomError("这是 \(bot.name) 正在使用的对话，不能归档。")
      }
      let pinned = archived == true ? false : pinned
      func flag(_ value: Bool?) -> String? { value.map { $0 ? "1" : "0" } }
      try rows(
        """
        INSERT INTO conversation_meta VALUES(?1,COALESCE(?2,0),COALESCE(?3,0))
        ON CONFLICT(conversation) DO UPDATE SET
          pinned=COALESCE(?2,pinned),archived=COALESCE(?3,archived)
        """, [id, flag(pinned), flag(archived)])
      return try conversation(id)
    }
  }

  /// Deletes a conversation with its turns, reports and queued messages. Project files are never
  /// touched. Returns the file cleanup to run once the surrounding transaction has committed.
  func delete(conversation id: String) throws -> () -> Void {
    let c = try conversation(id)
    if let bot = try bot(conversation: id) {
      throw LoomError("这是 \(bot.name) 正在使用的对话，不能删除。")
    }
    let owner: Lease
    do { owner = try lease(c) } catch { throw LoomError("对话正在运行，请先停止再删除。") }
    let snapshots = try withExtendedLifetime(owner) {
      try transaction { () throws -> [(run: String, store: String)] in
        let runs = "(SELECT id FROM turns WHERE conversation=?)"
        let snapshots = try rows("SELECT turn,store FROM checkpoints WHERE turn IN \(runs)", [id])
          .compactMap { r in r[0].flatMap { run in r[1].map { (run: run, store: $0) } } }
        if recordsRunJournal {
          try rows("DELETE FROM turn_event_details WHERE run IN \(runs)", [id])
          try rows("DELETE FROM journal WHERE run IN \(runs)", [id])
        }
        try rows("DELETE FROM reads WHERE conversation=?", [id])
        for table in ["turn_attempts", "events", "approvals", "citations", "turn_metrics", "checkpoints"] {
          try rows("DELETE FROM \(table) WHERE turn IN \(runs)", [id])
        }
        for table in ["queued_turns", "research_requests", "conversation_meta", "check_runs", "task_conversations", "turns"] {
          try rows("DELETE FROM \(table) WHERE conversation=?", [id])
        }
        try rows("DELETE FROM conversations WHERE id=?", [id])
        return snapshots
      }
    }
    return { [root] in
      let fm = FileManager.default
      // `lease` accepted the ID, so it is a UUID and these paths stay inside the profile.
      for folder in ["workspaces", "locks"] {
        try? fm.removeItem(at: root.appendingPathComponent(folder).appendingPathComponent(id))
      }
      if c.agent == .loom, let session = c.native?.split(separator: ":").last,
        session.range(of: #"^[A-Za-z0-9-]{1,64}\z"#, options: .regularExpression) != nil
      {
        try? fm.removeItem(at: root.appendingPathComponent("loom-agent/\(session).json"))
      }
      Checkpoints(root: root)?.forget(snapshots)
    }
  }

  /// Conversations whose title, questions or answers contain `query`, latest activity first.
  public func search(_ query: String, kind: Kind? = nil, limit: Int = 40) throws -> [ConversationMatch] {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return [] }
    guard query.utf8.count <= 512, !query.contains("\0") else { throw LoomError("搜索内容过长。") }
    let pattern = "%" + query.replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_") + "%"
    return try rows(
      """
      SELECT c.id,c.kind,c.title,m.archived,t.id,t.question,t.answer,
        c.title LIKE ?1 ESCAPE '\\',t.question LIKE ?1 ESCAPE '\\'
      FROM conversations c
      LEFT JOIN conversation_meta m ON m.conversation=c.id
      LEFT JOIN turns t ON t.rowid=(SELECT MAX(rowid) FROM turns WHERE conversation=c.id
        AND (question LIKE ?1 ESCAPE '\\' OR answer LIKE ?1 ESCAPE '\\'))
      WHERE (?2 IS NULL OR c.kind=?2) AND (t.id IS NOT NULL OR c.title LIKE ?1 ESCAPE '\\')
      ORDER BY COALESCE((SELECT MAX(rowid) FROM turns WHERE conversation=c.id),0) DESC,c.rowid DESC
      LIMIT ?3
      """, [pattern, kind?.rawValue, String(max(1, min(limit, 200)))]
    ).compactMap { r in
      guard let kind = Kind(rawValue: r[1] ?? "") else { return nil }
      let title = r[2] ?? ""
      // Text around a match says more than a title the list already shows.
      let field: ConversationMatch.Field = r[4] == nil ? .title : r[8] == "1" ? .question : .answer
      let text = field == .title ? title : (field == .question ? r[5] : r[6]) ?? ""
      return ConversationMatch(
        conversation: r[0]!, kind: kind, title: title, archived: r[3] == "1", field: field,
        turn: r[4], snippet: Self.snippet(text, around: query))
    }
  }

  /// One line of `text` with the first match near its start.
  static func snippet(_ text: String, around query: String, before: Int = 24, length: Int = 120) -> String {
    let match = text.range(of: query, options: .caseInsensitive)
    let start = match.flatMap {
      text.index($0.lowerBound, offsetBy: -before, limitedBy: text.startIndex)
    } ?? text.startIndex
    let end = text.index(start, offsetBy: length, limitedBy: text.endIndex) ?? text.endIndex
    let line = text[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return (start > text.startIndex ? "…" : "") + line + (end < text.endIndex ? "…" : "")
  }
}

extension Checkpoints {
  /// Drops the snapshot refs of deleted turns, so git can reclaim their objects.
  func forget(_ snapshots: [(run: String, store: String)]) {
    for (path, runs) in Dictionary(grouping: snapshots, by: \.store) {
      // Only stores this profile created.
      guard URL(fileURLWithPath: path).deletingLastPathComponent().standardizedFileURL
        == root.standardizedFileURL, FileManager.default.fileExists(atPath: path) else { continue }
      let commands = runs.flatMap { item in
        ["before", "after"].map { "delete refs/loom/\(item.run)/\($0)\n" }
      }.joined()
      _ = try? git.run(
        ["update-ref", "--stdin"], cwd: nil, env: ["GIT_DIR": path], input: Data(commands.utf8))
    }
  }
}

enum ConversationTitle {
  /// The question's first line, without its research brief. One too short to tell the
  /// conversation apart, or that only introduces the next, takes in the line after it.
  static func from(_ question: String) -> String {
    let lines = ResearchBrief.parse(question).question.split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    var title = ""
    for line in lines {
      title += (title.isEmpty ? "" : " ") + line
      if title.count >= 6, !title.hasSuffix(":"), !title.hasSuffix("：") { break }
    }
    return String(title.prefix(68))
  }
}
