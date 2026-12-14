import Foundation

/// What a conversation needs from the user, most urgent first.
/// Derived on every read from the last turn, the read marker and live approvals; never stored.
public enum Attention: String, Codable, CaseIterable, Comparable {
  case approval, failed, running, unread, idle

  public static func < (a: Attention, b: Attention) -> Bool {
    allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
  }
  /// Statuses that end a turn without an answer the user asked to stop.
  static let failures: Set<String> = ["failed", "timedOut", "interrupted"]

  public static func derive(status: String?, unseen: Bool, approvals: Int) -> Attention {
    if approvals > 0 { return .approval }
    guard let status else { return .idle }
    if status == "running" { return .running }
    if unseen && failures.contains(status) { return .failed }
    if unseen && status == "completed" { return .unread }
    return .idle
  }
}

public struct ConversationStatus: Codable, Equatable, Identifiable {
  public let id: String
  public let kind: Kind
  public let title: String
  public var attention: Attention
  /// Approvals waiting in this conversation.
  public let approvals: Int
  public let lastTurn: String?
  public let lastStatus: String?
  public let detail: String
  /// The last turn's position in storage; larger means more recent activity.
  public let activity: Int
}

extension Store {
  func migrateReads() throws {
    func needsMigration() throws -> Bool {
      try rows("SELECT 1 FROM sqlite_master WHERE type='table' AND name='reads'").isEmpty
    }
    guard try needsMigration() else { return }
    try transaction {
      guard try needsMigration() else { return }  // Another process may have upgraded first.
      try rows(
        """
        CREATE TABLE reads(conversation TEXT PRIMARY KEY REFERENCES conversations(id),
        turn TEXT NOT NULL REFERENCES turns(id))
        """)
      // History from before this table counts as seen, so an upgrade does not flag every
      // old conversation. A turn still running notifies when it ends.
      try rows(
        """
        INSERT INTO reads SELECT t.conversation,t.id FROM turns t
        WHERE t.rowid=(SELECT MAX(rowid) FROM turns WHERE conversation=t.conversation)
        AND t.status<>'running'
        """)
    }
  }

  /// Every conversation of `kind` (or both kinds), newest first, with what it needs from the user.
  /// `pending` is the live approval list; only the host that owns the runs has it.
  public func statuses(_ kind: Kind? = nil, pending: [PermissionRequest] = []) throws
    -> [ConversationStatus]
  {
    func load() throws -> [[String?]] {
      try rows(
        """
        SELECT c.id,c.kind,c.title,t.id,t.status,t.detail,t.rowid,r.turn
        FROM conversations c
        LEFT JOIN turns t ON t.rowid=(SELECT MAX(rowid) FROM turns WHERE conversation=c.id)
        LEFT JOIN reads r ON r.conversation=c.id
        WHERE ?1 IS NULL OR c.kind=?1 ORDER BY c.rowid DESC
        """, [kind?.rawValue])
    }
    var found = try load()
    // A run whose host exited still reads as running until someone recovers it.
    var recovered = false
    for row in found where row[4] == "running" {
      if let c = try? conversation(row[0]!), try recoverIfAbandoned(c) { recovered = true }
    }
    if recovered { found = try load() }
    let waiting = Dictionary(grouping: pending, by: \.conversation).mapValues(\.count)
    return found.compactMap { r in
      guard let kind = Kind(rawValue: r[1] ?? "") else { return nil }
      let approvals = waiting[r[0]!] ?? 0
      return ConversationStatus(
        id: r[0]!, kind: kind, title: r[2] ?? "",
        attention: .derive(status: r[4], unseen: r[3] != nil && r[3] != r[7], approvals: approvals),
        approvals: approvals, lastTurn: r[3], lastStatus: r[4], detail: r[5] ?? "",
        activity: Int(r[6] ?? "") ?? 0)
    }
  }

  /// Records that the user has seen `turn`. A running turn is not recorded, so its ending
  /// still counts as unseen; the marker only moves forward.
  public func markRead(_ conversation: String, turn: String) throws {
    try transaction {
      guard
        let row = try rows(
          "SELECT status FROM turns WHERE id=? AND conversation=?", [turn, conversation]
        ).first
      else { throw LoomError("Unknown turn") }
      guard row[0] != "running" else { return }
      try rows(
        """
        INSERT INTO reads VALUES(?1,?2) ON CONFLICT(conversation) DO UPDATE SET turn=excluded.turn
        WHERE (SELECT rowid FROM turns WHERE id=reads.turn) < (SELECT rowid FROM turns WHERE id=excluded.turn)
        """, [conversation, turn])
    }
  }
}

/// A change worth telling the user about, found by comparing two status snapshots.
public enum AttentionAlert: Equatable {
  case approval(ConversationStatus)
  case finished(ConversationStatus)
  case failed(ConversationStatus)

  public var status: ConversationStatus {
    switch self {
    case .approval(let s), .finished(let s), .failed(let s): return s
    }
  }

  /// Alerts for what changed since `previous`. `visible` is the conversation the user is
  /// looking at, which never alerts. A conversation absent from `previous` counts as idle,
  /// so a run started elsewhere still alerts when it ends.
  public static func changes(
    from previous: [String: ConversationStatus], to current: [ConversationStatus],
    visible: String?
  ) -> [AttentionAlert] {
    current.compactMap { s in
      guard s.id != visible else { return nil }
      let before = previous[s.id]
      switch s.attention {
      case .approval where s.approvals > (before?.approvals ?? 0): return .approval(s)
      case .unread where before?.attention != .unread || before?.lastTurn != s.lastTurn:
        return .finished(s)
      case .failed where before?.attention != .failed || before?.lastTurn != s.lastTurn:
        return .failed(s)
      default: return nil
      }
    }
  }
}
