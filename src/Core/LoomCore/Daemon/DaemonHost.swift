import CryptoKit
import Darwin
import Foundation
import LoomSystem

// loomd's in-process host: owns Store, the permission broker and native terminals, admits
// turns (directly or from the next-turn queue), tracks running turns and wakes followers.
// Method dispatch is in DaemonHost+Dispatch; the socket server is in DaemonServer.

final class StartReceipt {
  private let condition = NSCondition()
  private var result: Result<String, Error>?
  func finish(_ next: Result<String, Error>) {
    condition.lock()
    if result == nil {
      result = next
      condition.broadcast()
    }
    condition.unlock()
  }
  func wait() throws -> String {
    condition.lock()
    defer { condition.unlock() }
    while result == nil { condition.wait() }
    return try result!.get()
  }
}

final class DaemonHost {
  let db: Store
  let terminals: NativeTerminals
  let broker = PermissionBroker()
  let changes = NSCondition()
  let commands = NSLock()
  var clients = [String: TimeInterval]()
  var runs = [String: Cancellation]()
  var conversationRuns = [String: String]()
  var lastEnvironment = [String: LaunchEnvironment]()
  var lastInteractive = [String: Bool]()
  var restart = RestartState()
  /// Project checks in progress by run ID, and commits whose git command has not returned.
  var checks = [String: ActiveCheck]()
  var commits = 0
  let live = LiveChecks()
  /// The newest login-shell environment any client sent; scheduled bot turns use it.
  var latestEnvironment: LaunchEnvironment? {
    get { environmentLock.withLock { latest } }
    set { environmentLock.withLock { latest = newValue } }
  }
  private var latest: LaunchEnvironment?
  private let environmentLock = NSLock()
  var botTimer: DispatchSourceTimer?
  let socketPath: String
  private let onCommit: (RunEvent) -> Void
  let instanceID = UUID().uuidString
  init(_ store: Store, socketPath: String, onCommit: @escaping (RunEvent) -> Void) throws {
    terminals = try NativeTerminals(db: store, endpoint: socketPath)
    db = store
    self.onCommit = onCommit
    self.socketPath = socketPath
    try db.reconcileQueueOnStartup()
    try db.reconcileCheckRuns()
    startBotScheduler()
  }
  private func notify() {
    changes.lock()
    changes.broadcast()
    changes.unlock()
  }

  private func signature(_ p: Fields) throws -> String {
    let bytes = try JSONSerialization.data(withJSONObject: p, options: .sortedKeys)
    return Data(SHA256.hash(data: bytes)).base64EncodedString()
  }
  func receipt(_ method: String, _ p: Fields) throws -> Any? {
    let key = try p.field("request")
    guard key.utf8.count <= 256 else { throw LoomError("Request ID too long") }
    guard
      let row = try db.rows(
        "SELECT signature,result FROM receipts WHERE method=? AND request=?", [method, key]
      ).first
    else { return nil }
    guard try row[0] == signature(p) else {
      throw LoomError("Request ID already used with a different payload")
    }
    return try JSONSerialization.jsonObject(with: Data(row[1]!.utf8), options: .fragmentsAllowed)
  }
  func remember(_ method: String, _ p: Fields, _ result: Any) throws {
    let bytes = try JSONSerialization.data(withJSONObject: result, options: .fragmentsAllowed)
    try db.rows(
      "INSERT INTO receipts VALUES(?,?,?,?)",
      [method, p["request"], try signature(p), String(decoding: bytes, as: UTF8.self)])
  }

  func launchTurn(
    conversation: String, question: String, request: String, access: AccessMode,
    timeout: Int, retryOf: String?, modelChange: ChatModelChange?,
    interactive: Bool, env: LaunchEnvironment?, queuedID: String?,
    onAdmitted: ((String) throws -> Void)?
  ) -> StartReceipt {
    let run = UUID().uuidString
    let cancel = Cancellation()
    let started = StartReceipt()
    let writable = access.writable
    let now = ProcessInfo.processInfo.systemUptime
    clients = clients.filter { $0.value > now }
    let approvals = writable && (interactive || !clients.isEmpty) ? broker : nil
    runs[run] = cancel
    conversationRuns[conversation] = run
    cancelAutomaticChecks(conversation)
    if let env { lastEnvironment[conversation] = env }
    if interactive { lastInteractive[conversation] = true }
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      var finishedStatus: String?
      do {
        let result = try db.send(
          conversation, question: question, request: request, access: access,
          cancellation: cancel, timeout: Double(timeout), approvals: approvals, retryOf: retryOf,
          modelChange: modelChange, environmentOverride: env, runID: run,
          onStarted: { id in
            if let onAdmitted { try onAdmitted(id) }
            if let queuedID { try self.db.completeQueuedTurnAdmission(queuedID) }
          }
        ) { event in
          self.onCommit(event)
          if event.type == "started" || event.type == "existing" {
            started.finish(.success(event.runID))
          }
          self.notify()
        }
        finishedStatus = result.status
        started.finish(.success(result.id))
      } catch {
        if let queuedID {
          _ = try? db.pauseClaimedQueuedTurn(queuedID, reason: error.localizedDescription)
        }
        started.finish(.failure(error))
      }
      commands.withLock {
        _ = runs.removeValue(forKey: run)
        if conversationRuns[conversation] == run {
          conversationRuns.removeValue(forKey: conversation)
        }
      }
      // A storage error after admission may leave a running projection. The OS lease
      // has been released, so recovery is safe even if another turn started.
      if let c = try? db.conversation(conversation) { _ = try? db.recoverIfAbandoned(c) }
      if let status = finishedStatus {
        if status == "completed" {
          if !startAutomaticChecks(conversation: conversation, run: run, request: request, access: access) {
            scheduleNextQueuedTurn(conversation)
          }
        } else {
          let reason =
            status == "cancelled"
            ? "当前回合已停止，队列已暂停"
            : "上一回合未完成（\(status)），队列已暂停"
          _ = try? db.pauseQueue(conversation, reason: reason)
        }
      }
      notify()
    }
    return started
  }

  func scheduleNextQueuedTurn(_ conversation: String) {
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      var claimedItem: QueuedTurn?
      commands.withLock {
        guard conversationRuns[conversation] == nil, !restart.closing else { return }
        let env = lastEnvironment[conversation]
        let interactive = lastInteractive[conversation] ?? false
        guard let item = try? db.claimNextQueuedTurn(conversation, environmentOverride: env) else {
          return
        }
        claimedItem = item
        _ = launchTurn(
          conversation: item.conversation,
          question: item.question,
          request: item.request,
          access: item.access.persistedForQueue,
          timeout: TurnLimit.standard,
          retryOf: nil,
          modelChange: item.modelChange,
          interactive: interactive,
          env: env,
          queuedID: item.id,
          onAdmitted: nil)
      }
      if claimedItem == nil { notify() }
    }
  }

  func start(_ p: Fields, env: LaunchEnvironment?) throws -> String {
    if let found = try receipt("run.start", p) as? String { return found }
    let change = try ChatModelChange.parse(p)
    let conversation = try p.field("conversation")
    let question = try p.field("question")
    let request = try p.field("request")
    let access = AccessMode(access: p["access"], write: p["write"] == "1")
    guard let timeout = Int(p["timeout"] ?? String(TurnLimit.standard)),
      (1...TurnLimit.maximum).contains(timeout)
    else {
      throw LoomError("Invalid timeout")
    }
    let started = launchTurn(
      conversation: conversation, question: question, request: request, access: access,
      timeout: timeout, retryOf: p["retry"], modelChange: change,
      interactive: p["interactive"] == "1", env: env, queuedID: nil,
      onAdmitted: { id in try self.remember("run.start", p, id) })
    return try started.wait()
  }

}
