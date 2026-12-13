import Foundation

extension AccessMode {
  /// Permission mode safe to persist in queued turns.
  /// `full` is NEVER persisted and always downgrades to `ask`.
  public var persistedForQueue: AccessMode {
    self == .full ? .ask : self
  }
}

public enum QueuedTurnState: String, Codable, Equatable, Sendable {
  case queued
  case paused
  case dispatching
}

public struct QueuedTurn: Codable, Equatable, Identifiable, Sendable {
  public let id: String
  public let conversation: String
  public let position: Int
  public var question: String
  public var attachments: [String]
  /// Persisted permission intent. Never `.full` (strictly downgraded to `.ask`).
  public var access: AccessMode
  public var expectedModel: String?
  public var nextModel: String?
  public var modelSpecified: Bool
  /// Stable idempotency request ID reused when dispatched to `run.start` / `Store.send`.
  public let request: String
  public var state: QueuedTurnState
  public var notice: String?
  public let createdAt: Double
  public var updatedAt: Double

  public var modelChange: ChatModelChange? {
    modelSpecified ? ChatModelChange(expected: expectedModel, target: nextModel) : nil
  }

  public init(
    id: String, conversation: String, position: Int, question: String,
    attachments: [String] = [], access: AccessMode, expectedModel: String? = nil,
    nextModel: String? = nil, modelSpecified: Bool = false, request: String,
    state: QueuedTurnState = .queued, notice: String? = nil, createdAt: Double, updatedAt: Double
  ) {
    self.id = id
    self.conversation = conversation
    self.position = position
    self.question = question
    self.attachments = attachments
    self.access = access.persistedForQueue
    self.expectedModel = expectedModel
    self.nextModel = nextModel
    self.modelSpecified = modelSpecified
    self.request = request
    self.state = state
    self.notice = notice
    self.createdAt = createdAt
    self.updatedAt = updatedAt
  }
}

extension Store {
  static let fullDowngradeNotice = "排队消息不保留「全部授权」，已降级为「问我」"
  static let restartPausedNotice = "后台已重启，请确认后继续发送"

  func migrateTurnQueue() throws {
    try rows(
      """
      CREATE TABLE IF NOT EXISTS queued_turns(
        id TEXT PRIMARY KEY,
        conversation TEXT NOT NULL REFERENCES conversations(id),
        position INTEGER NOT NULL,
        question TEXT NOT NULL,
        attachments TEXT NOT NULL DEFAULT '[]',
        access TEXT NOT NULL CHECK(access IN ('read','ask','auto')),
        expectedModel TEXT,
        nextModel TEXT,
        modelSpecified INTEGER NOT NULL DEFAULT 0,
        request TEXT NOT NULL UNIQUE,
        state TEXT NOT NULL CHECK(state IN ('queued','paused','dispatching')),
        notice TEXT,
        createdAt REAL NOT NULL,
        updatedAt REAL NOT NULL
      )
      """)
    try rows(
      "CREATE INDEX IF NOT EXISTS queued_turns_by_conversation ON queued_turns(conversation, position)"
    )
  }

  private static func sanitizeQueueAttachments(_ raw: [String]) throws -> [String] {
    var clean = [String]()
    var seen = Set<String>()
    for entry in raw {
      let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      guard trimmed.utf8.count <= 512, !trimmed.contains("\0"),
        !trimmed.hasPrefix("/"),
        !trimmed.split(separator: "/").contains("..")
      else {
        throw LoomError("Invalid attachment reference")
      }
      if seen.insert(trimmed).inserted {
        clean.append(trimmed)
      }
      guard clean.count <= 32 else { throw LoomError("Too many attachments") }
    }
    return clean
  }

  private func decodeQueuedTurn(_ row: [String?]) throws -> QueuedTurn {
    guard let id = row[0], let conversation = row[1],
      let posStr = row[2], let position = Int(posStr),
      let question = row[3],
      let attachmentsJSON = row[4],
      let accessRaw = row[5], let access = AccessMode(rawValue: accessRaw),
      let request = row[9],
      let stateRaw = row[10], let state = QueuedTurnState(rawValue: stateRaw),
      let createdStr = row[12], let createdAt = Double(createdStr),
      let updatedStr = row[13], let updatedAt = Double(updatedStr)
    else {
      throw LoomError("Corrupted queued turn record")
    }
    // Defensive guard: never surface `.full` even if an external writer mutated the database.
    let safeAccess = access.persistedForQueue
    let attachments =
      (try? JSONDecoder().decode([String].self, from: Data(attachmentsJSON.utf8))) ?? []
    return QueuedTurn(
      id: id, conversation: conversation, position: position, question: question,
      attachments: attachments, access: safeAccess, expectedModel: row[6], nextModel: row[7],
      modelSpecified: row[8] == "1", request: request, state: state, notice: row[11],
      createdAt: createdAt, updatedAt: updatedAt)
  }

  private func selectQueuedTurn(_ id: String) throws -> QueuedTurn? {
    guard
      let row = try rows(
        """
        SELECT id,conversation,position,question,attachments,access,
               expectedModel,nextModel,modelSpecified,request,state,notice,createdAt,updatedAt
        FROM queued_turns WHERE id=?
        """, [id]
      ).first
    else { return nil }
    return try decodeQueuedTurn(row)
  }

  public func queuedTurns(_ conversation: String) throws -> [QueuedTurn] {
    _ = try self.conversation(conversation)
    return try rows(
      """
      SELECT id,conversation,position,question,attachments,access,
             expectedModel,nextModel,modelSpecified,request,state,notice,createdAt,updatedAt
      FROM queued_turns WHERE conversation=? ORDER BY position ASC, rowid ASC
      """, [conversation]
    ).map(decodeQueuedTurn)
  }

  private func resolveQueuedAccess(_ requested: AccessMode?, for c: Conversation) throws -> (
    access: AccessMode, downgradedFromFull: Bool
  ) {
    if c.kind == .research {
      if let requested, requested.writable {
        throw LoomError("Research is read-only")
      }
      return (.read, false)
    }
    let mode = requested ?? .ask
    guard c.agent.supports(mode) else {
      throw LoomError("\(c.agent.name) 不支持「\(mode.rawValue)」权限模式。")
    }
    if c.agent.isCustomACP && !mode.writable {
      throw LoomError("通用 ACP 启动器使用自己的工具权限。请在 Chat 中明确允许本回合编辑。")
    }
    let downgraded = mode == .full
    return (mode.persistedForQueue, downgraded)
  }

  private func validateQueuedModelChange(_ change: ChatModelChange?, for c: Conversation) throws {
    guard let change else { return }
    guard c.kind == .chat, !c.agent.isCustomACP else {
      throw LoomError("此会话不支持切换模型。")
    }
    try validateModel(change.target)
  }

  @discardableResult
  public func enqueueTurn(
    _ conversationID: String, question: String, request: String = UUID().uuidString,
    access: AccessMode? = nil, modelChange: ChatModelChange? = nil,
    attachments: [String] = [], paused: Bool = false, notice: String? = nil,
    now: Double = Date().timeIntervalSince1970
  ) throws -> QueuedTurn {
    try validateInput(question: question, request: request)
    let cleanAttachments = try Self.sanitizeQueueAttachments(attachments)
    let c = try conversation(conversationID)
    let (safeAccess, downgradedFromFull) = try resolveQueuedAccess(access, for: c)
    try validateQueuedModelChange(modelChange, for: c)
    let attachmentsData = try JSONEncoder().encode(cleanAttachments)
    let attachmentsJSON = String(decoding: attachmentsData, as: UTF8.self)
    let effectiveNotice: String? = {
      switch (notice, downgradedFromFull) {
      case (let n?, true): return "\(n) · \(Self.fullDowngradeNotice)"
      case (let n?, false): return n
      case (nil, true): return Self.fullDowngradeNotice
      case (nil, false): return nil
      }
    }()

    return try transaction {
      if let existingRow = try rows(
        """
        SELECT id,conversation,position,question,attachments,access,
               expectedModel,nextModel,modelSpecified,request,state,notice,createdAt,updatedAt
        FROM queued_turns WHERE request=?
        """, [request]
      ).first {
        let existing = try decodeQueuedTurn(existingRow)
        guard existing.conversation == conversationID, existing.question == question else {
          throw LoomError("Request ID already used for another queued message")
        }
        return existing
      }
      if !(try rows("SELECT 1 FROM turns WHERE conversation=? AND request=?", [conversationID, request]))
        .isEmpty
      {
        throw LoomError("Request ID already dispatched")
      }
      let nextPos =
        (Int(
          try rows(
            "SELECT COALESCE(MAX(position),0) FROM queued_turns WHERE conversation=?",
            [conversationID]
          ).first?[0] ?? "0") ?? 0) + 1
      let id = UUID().uuidString
      let state: QueuedTurnState = paused ? .paused : .queued
      try rows(
        """
        INSERT INTO queued_turns(
          id,conversation,position,question,attachments,access,
          expectedModel,nextModel,modelSpecified,request,state,notice,createdAt,updatedAt
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        [
          id, conversationID, String(nextPos), question, attachmentsJSON, safeAccess.rawValue,
          modelChange?.expected, modelChange?.target, modelChange == nil ? "0" : "1",
          request, state.rawValue, effectiveNotice, String(now), String(now),
        ])
      guard let inserted = try selectQueuedTurn(id) else {
        throw LoomError("Queued message missing after insert")
      }
      return inserted
    }
  }

  @discardableResult
  public func updateQueuedTurn(
    _ id: String, question: String? = nil, access: AccessMode? = nil,
    modelChange: ChatModelChange?? = nil, attachments: [String]? = nil,
    resume: Bool = false, now: Double = Date().timeIntervalSince1970
  ) throws -> QueuedTurn {
    try transaction {
      guard let existing = try selectQueuedTurn(id) else {
        throw LoomError("Queued message no longer exists")
      }
      guard existing.state != .dispatching else {
        throw LoomError("Queued message is already starting")
      }
      let c = try conversation(existing.conversation)
      let nextQuestion = question ?? existing.question
      try validateInput(question: nextQuestion, request: existing.request)
      let nextAttachments = try attachments.map(Self.sanitizeQueueAttachments) ?? existing.attachments
      let attachmentsJSON = String(decoding: try JSONEncoder().encode(nextAttachments), as: UTF8.self)

      let nextAccess: AccessMode
      var nextNotice = existing.notice
      if let access {
        let resolved = try resolveQueuedAccess(access, for: c)
        nextAccess = resolved.access
        if resolved.downgradedFromFull {
          nextNotice = Self.fullDowngradeNotice
        } else if nextNotice == Self.fullDowngradeNotice {
          nextNotice = nil
        }
      } else {
        nextAccess = existing.access.persistedForQueue
      }

      let nextModelSpecified: Bool
      let nextExpectedModel: String?
      let nextTargetModel: String?
      if let modelChange {
        try validateQueuedModelChange(modelChange, for: c)
        nextModelSpecified = modelChange != nil
        nextExpectedModel = modelChange?.expected
        nextTargetModel = modelChange?.target
      } else {
        nextModelSpecified = existing.modelSpecified
        nextExpectedModel = existing.expectedModel
        nextTargetModel = existing.nextModel
      }

      let nextState: QueuedTurnState = resume ? .queued : existing.state
      if resume && nextNotice != Self.fullDowngradeNotice {
        nextNotice = nil
      }

      try rows(
        """
        UPDATE queued_turns
        SET question=?, attachments=?, access=?, expectedModel=?, nextModel=?,
            modelSpecified=?, state=?, notice=?, updatedAt=?
        WHERE id=? AND state<>'dispatching'
        """,
        [
          nextQuestion, attachmentsJSON, nextAccess.rawValue, nextExpectedModel, nextTargetModel,
          nextModelSpecified ? "1" : "0", nextState.rawValue, nextNotice, String(now), id,
        ])
      guard let updated = try selectQueuedTurn(id) else {
        throw LoomError("Queued message missing after update")
      }
      return updated
    }
  }

  @discardableResult
  public func cancelQueuedTurn(_ id: String) throws -> QueuedTurn {
    try transaction {
      guard let existing = try selectQueuedTurn(id) else {
        throw LoomError("Queued message no longer exists")
      }
      guard existing.state != .dispatching else {
        throw LoomError("Queued message is already starting")
      }
      try rows("DELETE FROM queued_turns WHERE id=? AND state<>'dispatching'", [id])
      guard try rows("SELECT changes()").first?[0] == "1" else {
        throw LoomError("Queued message is already starting")
      }
      return existing
    }
  }

  @discardableResult
  public func pauseQueue(
    _ conversationID: String, reason: String, now: Double = Date().timeIntervalSince1970
  ) throws -> Int {
    try transaction {
      try rows(
        """
        UPDATE queued_turns SET state='paused', notice=?, updatedAt=?
        WHERE conversation=? AND state IN ('queued','dispatching')
        """, [reason, String(now), conversationID])
      return Int(try rows("SELECT changes()").first?[0] ?? "0") ?? 0
    }
  }

  @discardableResult
  public func resumeQueue(
    _ conversationID: String, now: Double = Date().timeIntervalSince1970
  ) throws -> [QueuedTurn] {
    try transaction {
      _ = try conversation(conversationID)
      try pruneDispatchedQueueItems(conversationID)
      try rows(
        """
        UPDATE queued_turns
        SET state='queued',
            notice=CASE WHEN notice=? THEN notice ELSE NULL END,
            updatedAt=?
        WHERE conversation=? AND state='paused'
        """, [Self.fullDowngradeNotice, String(now), conversationID])
      return try queuedTurns(conversationID)
    }
  }

  /// Reconciles queued turns after a daemon restart:
  /// 1. Removes entries whose `request` already exists in `turns` (prevents duplicate consumption).
  /// 2. Pauses remaining `queued` / `dispatching` entries so nothing auto-runs unattended after restart.
  public func reconcileQueueOnStartup(now: Double = Date().timeIntervalSince1970) throws {
    try transaction {
      try rows(
        """
        DELETE FROM queued_turns
        WHERE EXISTS(
          SELECT 1 FROM turns t
          WHERE t.conversation=queued_turns.conversation AND t.request=queued_turns.request
        )
        """)
      try rows(
        """
        UPDATE queued_turns
        SET state='paused',
            notice=CASE
              WHEN notice IS NOT NULL AND notice<>'' AND notice<>? THEN ?||' · '||notice
              ELSE ?
            END,
            updatedAt=?
        WHERE state IN ('queued','dispatching')
        """,
        [
          Self.restartPausedNotice, Self.restartPausedNotice, Self.restartPausedNotice,
          String(now),
        ])
    }
  }

  private func pruneDispatchedQueueItems(_ conversationID: String) throws {
    try rows(
      """
      DELETE FROM queued_turns
      WHERE conversation=? AND EXISTS(
        SELECT 1 FROM turns t
        WHERE t.conversation=queued_turns.conversation AND t.request=queued_turns.request
      )
      """, [conversationID])
  }

  /// Atomically claims the head queued turn for `conversationID` if it is eligible to run.
  /// If configuration is invalid (disabled agent, missing project, stale model), pauses the item instead.
  func claimNextQueuedTurn(
    _ conversationID: String, environmentOverride: LaunchEnvironment? = nil,
    now: Double = Date().timeIntervalSince1970
  ) throws -> QueuedTurn? {
    try transaction {
      try pruneDispatchedQueueItems(conversationID)
      if !(try rows(
        "SELECT 1 FROM queued_turns WHERE conversation=? AND state='dispatching' LIMIT 1",
        [conversationID]
      )).isEmpty {
        return nil
      }
      if !(try rows(
        "SELECT 1 FROM turns WHERE conversation=? AND status='running' LIMIT 1", [conversationID]
      )).isEmpty {
        return nil
      }
      guard
        let headRow = try rows(
          """
          SELECT id,conversation,position,question,attachments,access,
                 expectedModel,nextModel,modelSpecified,request,state,notice,createdAt,updatedAt
          FROM queued_turns WHERE conversation=? ORDER BY position ASC, rowid ASC LIMIT 1
          """, [conversationID]
        ).first
      else { return nil }
      let head = try decodeQueuedTurn(headRow)
      // Preserve strict FIFO ordering: never skip over a paused head item.
      guard head.state == .queued else { return nil }

      do {
        let c = try conversation(conversationID)
        _ = try directory(c)
        let settings = try agentSettings(c.agent, snapshot: environmentOverride)
        guard settings.enabled else {
          throw LoomError("\(c.agent.name) is disabled. Enable it in Agent Settings.")
        }
        _ = try settings.executable()
        if head.modelSpecified {
          _ = try applying(head.modelChange, to: c, defaultModel: settings.model)
        }
        if c.kind == .chat {
          guard c.agent.supports(head.access) else {
            throw LoomError("\(c.agent.name) 不支持「\(head.access.rawValue)」权限模式。")
          }
          if c.agent.isCustomACP && !head.access.writable {
            throw LoomError("通用 ACP 启动器使用自己的工具权限。请在 Chat 中明确允许本回合编辑。")
          }
        }
      } catch {
        try rows(
          "UPDATE queued_turns SET state='paused', notice=?, updatedAt=? WHERE id=?",
          [error.localizedDescription, String(now), head.id])
        return nil
      }

      try rows(
        "UPDATE queued_turns SET state='dispatching', updatedAt=? WHERE id=? AND state='queued'",
        [String(now), head.id])
      guard try rows("SELECT changes()").first?[0] == "1" else { return nil }
      return try selectQueuedTurn(head.id)
    }
  }

  /// Removes a queued item inside the same SQLite transaction that admits its turn into `turns`.
  func completeQueuedTurnAdmission(_ id: String) throws {
    try rows("DELETE FROM queued_turns WHERE id=?", [id])
  }

  /// If dispatching fails before admission, revert the claimed item to paused with an explanation.
  func pauseClaimedQueuedTurn(
    _ id: String, reason: String, now: Double = Date().timeIntervalSince1970
  ) throws {
    try rows(
      "UPDATE queued_turns SET state='paused', notice=?, updatedAt=? WHERE id=? AND state='dispatching'",
      [reason, String(now), id])
  }
}
