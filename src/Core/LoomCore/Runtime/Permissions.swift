import CryptoKit
import Foundation

// Tool approval flow: PermissionRequest/Answer, the shared PermissionBroker that clients
// answer, and TurnPermissions, which queues one turn's requests and replies to the agent.

public struct PermissionRequest: Identifiable, Codable, Equatable, Sendable {
  public let id: UUID
  public let runID, attempt, conversation, providerRequestID, tool, detail: String
  public let agent: Agent
  let deadline: TimeInterval
  /// What "allow for this conversation" would cover; nil when the request cannot be scoped.
  /// Absent from daemons that predate session rules.
  public var sessionScope: SessionScope? = nil
}

/// A conversation-wide allowance: every file edit, or one exact command.
public enum SessionScope: Codable, Equatable, Sendable {
  case edits
  case command(String)

  static let editTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit", "file change"]
  static let commandTools: Set<String> = ["Bash", "command"]

  /// Reads the reviewed preview. Requests without a readable target are never scoped.
  static func of(tool: String, detail: String) -> SessionScope? {
    if editTools.contains(tool) { return .edits }
    guard commandTools.contains(tool),
      let json = try? JSONSerialization.jsonObject(with: Data(detail.utf8)) as? [String: Any]
    else { return nil }
    let command = (json["command"] ?? (json["input"] as? [String: Any])?["command"]) as? String
    guard let command, !command.isEmpty, command.utf8.count <= 4096 else { return nil }
    return .command(command)
  }
}

public enum PermissionAnswer: String, Codable, Equatable {
  case accepted, alreadyAnswered, conflict, expired, storageFailure
}

/// Only the host that owns the running turn has this broker. Answers are bound to
/// immutable request identities; the protocol worker is the sole deliverer.
public final class PermissionBroker: @unchecked Sendable {
  private struct Entry {
    let request: PermissionRequest
    let order: UInt64
    let accepting: () -> Bool
    let persist: (Bool) throws -> Void
    var allow: Bool?
  }
  private let lock = NSLock()
  private var entries = [UUID: Entry]()
  private var sequence: UInt64 = 0
  private var notify: ((PermissionRequest) -> Void)?
  /// Allowances by conversation. Kept in memory only, so they end with loomd.
  private var sessionRules = [String: [SessionScope]]()
  public init(onRequest: ((PermissionRequest) -> Void)? = nil) { notify = onRequest }
  public func onPresent(_ handler: @escaping (PermissionRequest) -> Void) {
    lock.withLock { notify = handler }
  }
  public var pending: [PermissionRequest] {
    lock.withLock {
      entries.values.filter {
        $0.allow == nil && $0.request.deadline > ProcessInfo.processInfo.systemUptime
      }
      .sorted { $0.order < $1.order }.map(\.request)
    }
  }
  func present(
    _ request: PermissionRequest, accepting: @escaping () -> Bool,
    persist: @escaping (Bool) throws -> Void
  ) {
    let handler = lock.withLock {
      sequence += 1
      entries[request.id] = Entry(
        request: request, order: sequence, accepting: accepting, persist: persist)
      return notify
    }
    handler?(request)
  }
  /// Whether an earlier "allow for this conversation" covers this request.
  func allowsForSession(_ conversation: String, scope: SessionScope?) -> Bool {
    guard let scope else { return false }
    return lock.withLock { sessionRules[conversation]?.contains(scope) == true }
  }
  public func sessionRules(_ conversation: String) -> [SessionScope] {
    lock.withLock { sessionRules[conversation] ?? [] }
  }
  public func clearSessionRules(_ conversation: String) {
    _ = lock.withLock { sessionRules.removeValue(forKey: conversation) }
  }
  /// `remember` also allows later requests in the same scope for this conversation.
  @discardableResult public func answer(
    _ request: PermissionRequest, allow: Bool, remember: Bool = false
  ) -> PermissionAnswer {
    let result = answerOnce(request, allow: allow)
    if result == .accepted, allow, remember, let scope = request.sessionScope {
      lock.withLock {
        var rules = sessionRules[request.conversation] ?? []
        if !rules.contains(scope) { rules.append(scope) }
        sessionRules[request.conversation] = Array(rules.suffix(64))
      }
    }
    return result
  }
  private func answerOnce(_ request: PermissionRequest, allow: Bool) -> PermissionAnswer {
    lock.withLock {
      guard let entry = entries[request.id], entry.request == request else { return .expired }
      if let previous = entry.allow { return previous == allow ? .alreadyAnswered : .conflict }
      guard entry.accepting(), ProcessInfo.processInfo.systemUptime < request.deadline else {
        return .expired
      }
      do { try entry.persist(allow) } catch {
        entries[request.id]?.allow = false
        return .storageFailure
      }
      entries[request.id]?.allow = allow
      return .accepted
    }
  }
  func decision(for request: PermissionRequest) -> Bool? {
    lock.withLock { entries[request.id]?.allow }
  }
  func dismiss(_ request: PermissionRequest) {
    _ = lock.withLock { entries.removeValue(forKey: request.id) }
  }
}

final class TurnPermissions {
  private struct Waiting {
    let request: PermissionRequest
    let reply: (Bool) throws -> Void
  }
  let run: String
  private let attempt = UUID().uuidString
  private let c: Conversation
  private let broker: PermissionBroker?
  private let deadline: TimeInterval
  private let cancellation: Cancellation
  private let record: (PermissionRequest, String, Bool?) throws -> Void
  private var seen = [String: Data]()
  private var waiting = [Waiting]()
  private var registered = [PermissionRequest]()

  init(
    run: String, conversation: Conversation, broker: PermissionBroker?, cancellation: Cancellation,
    deadline: TimeInterval, record: @escaping (PermissionRequest, String, Bool?) throws -> Void
  ) {
    self.run = run
    c = conversation
    self.broker = broker
    self.deadline = deadline
    self.cancellation = cancellation
    self.record = record
  }
  func answer(_ r: PermissionRequest, allow: Bool) -> PermissionAnswer {
    guard r.runID == run, r.attempt == attempt else { return .expired }
    return broker?.answer(r, allow: allow) ?? .expired
  }

  @discardableResult func withdraw(key: String) throws -> Bool {
    guard let idx = waiting.firstIndex(where: { $0.request.providerRequestID == key }) else {
      return false
    }
    let r = waiting.remove(at: idx).request
    broker?.dismiss(r)
    try record(r, "expired", nil)
    return true
  }
  func request(key: String, tool: String, detail: String?, reply: @escaping (Bool) throws -> Void)
    throws
  {
    let fingerprint = Data(SHA256.hash(data: Data((tool + "\0" + (detail ?? "")).utf8)))
    if let original = seen[key] {
      guard original == fingerprint else {
        throw LoomError("Agent changed a pending approval request")
      }
      return
    }
    seen[key] = fingerprint
    guard seen.count <= 1024 else { throw LoomError("Approval request budget exceeded") }
    var r = PermissionRequest(
      id: UUID(), runID: run, attempt: attempt, conversation: c.id, providerRequestID: key,
      tool: tool, detail: detail ?? "", agent: c.agent,
      deadline: min(deadline, ProcessInfo.processInfo.systemUptime + 600))
    r.sessionScope = detail.flatMap { SessionScope.of(tool: tool, detail: $0) }
    try record(r, "requested", nil)
    let w = Waiting(request: r, reply: reply)
    if let broker, broker.allowsForSession(c.id, scope: r.sessionScope),
      !cancellation.isCancelled, ProcessInfo.processInfo.systemUptime < r.deadline
    {
      try record(r, "decided", true)
      try deliver(w, allow: true)
      return
    }
    guard let broker, let detail, !detail.isEmpty, detail.utf8.count <= 16_384,
      !cancellation.isCancelled, ProcessInfo.processInfo.systemUptime < r.deadline
    else {
      try record(r, "decided", false)
      try deliver(w, allow: false)
      return
    }
    waiting.append(w)
    registered.append(r)
    broker.present(r, accepting: { [cancellation] in !cancellation.isCancelled }) {
      [record] allow in try record(r, "decided", allow)
    }
  }
  func pump() throws {
    for w in waiting {
      let r = w.request
      let expired = ProcessInfo.processInfo.systemUptime >= r.deadline
      let answer = broker?.decision(for: r)
      guard let allow = (cancellation.isCancelled || expired) ? false : answer
      else { continue }
      waiting.removeAll { $0.request.id == r.id }
      if answer == nil {
        broker?.dismiss(r)
        try record(r, "decided", false)
      }
      try deliver(w, allow: allow)
    }
  }
  private func deliver(_ w: Waiting, allow: Bool) throws {
    // Write-ahead state: a crash after the pipe write must never replay an authorization.
    try record(w.request, "deliveryUnknown", allow)
    // If writing the journal stalled until the deadline, close the run instead
    // of sending an authorization that has already expired.
    if allow {
      if cancellation.isCancelled { throw Stop.cancelled }
      if ProcessInfo.processInfo.systemUptime >= w.request.deadline { throw Stop.timeout }
    }
    try w.reply(allow)
    try record(w.request, "delivered", allow)
  }
  var hasPending: Bool { !waiting.isEmpty }
  func finish() throws {
    let unresolved = waiting
    waiting.removeAll()
    for r in registered { broker?.dismiss(r) }
    for w in unresolved { try record(w.request, "expired", nil) }
  }
}

extension Store {
  func recordApproval(_ r: PermissionRequest, _ state: String, _ allow: Bool?) throws {
    let decision = allow.map { $0 ? "allow" : "deny" }
    try transaction {
      if state == "requested" {
        try rows(
          "INSERT INTO approvals(id,turn,attempt,providerRequest,tool,delivery) VALUES(?,?,?,?,?,?)",
          [r.id.uuidString, r.runID, r.attempt, r.providerRequestID, r.tool, state])
      } else {
        let previous: [String]
        switch state {
        case "decided": previous = ["requested"]
        case "deliveryUnknown": previous = ["decided"]
        case "delivered": previous = ["deliveryUnknown"]
        case "expired": previous = ["requested", "decided"]
        default: throw LoomError("Unsupported approval transition")
        }
        let slots = previous.map { _ in "?" }.joined(separator: ",")
        try rows(
          "UPDATE approvals SET delivery=?,decision=COALESCE(?,decision) WHERE id=? AND turn=? AND attempt=? AND delivery IN ("
            + slots + ")",
          [state, decision, r.id.uuidString, r.runID, r.attempt] + previous)
        guard try rows("SELECT changes()").first?[0] == "1" else {
          throw LoomError("Approval is no longer current")
        }
      }
      try rows(
        "INSERT INTO events VALUES(?,?,?)",
        [
          r.runID, "approval",
          [r.id.uuidString, r.tool, state, decision].compactMap { $0 }.joined(separator: " · "),
        ])
    }
  }
}
