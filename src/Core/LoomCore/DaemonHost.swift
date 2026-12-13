import CryptoKit
import Darwin
import Foundation
import LoomSystem

private final class StartReceipt {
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

private final class DaemonHost {
  let db: Store
  let terminals: NativeTerminals
  let broker = PermissionBroker()
  private let changes = NSCondition()
  private let commands = NSLock()
  private var clients = [String: TimeInterval]()
  private var runs = [String: Cancellation]()
  private var conversationRuns = [String: String]()
  private var lastEnvironment = [String: LaunchEnvironment]()
  private var lastInteractive = [String: Bool]()
  private let socketPath: String
  private let onCommit: (RunEvent) -> Void
  private let instanceID = UUID().uuidString
  init(_ store: Store, socketPath: String, onCommit: @escaping (RunEvent) -> Void) throws {
    terminals = try NativeTerminals(db: store, endpoint: socketPath)
    db = store
    self.onCommit = onCommit
    self.socketPath = socketPath
    try db.reconcileQueueOnStartup()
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
  private func receipt(_ method: String, _ p: Fields) throws -> Any? {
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
  private func remember(_ method: String, _ p: Fields, _ result: Any) throws {
    let bytes = try JSONSerialization.data(withJSONObject: result, options: .fragmentsAllowed)
    try db.rows(
      "INSERT INTO receipts VALUES(?,?,?,?)",
      [method, p["request"], try signature(p), String(decoding: bytes, as: UTF8.self)])
  }

  private func launchTurn(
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
          scheduleNextQueuedTurn(conversation)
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

  private func scheduleNextQueuedTurn(_ conversation: String) {
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      var claimedItem: QueuedTurn?
      commands.withLock {
        guard conversationRuns[conversation] == nil else { return }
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
          timeout: 300,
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

  private func start(_ p: Fields, env: LaunchEnvironment?) throws -> String {
    if let found = try receipt("run.start", p) as? String { return found }
    let change = try ChatModelChange.parse(p)
    let conversation = try p.field("conversation")
    let question = try p.field("question")
    let request = try p.field("request")
    let access = AccessMode(access: p["access"], write: p["write"] == "1")
    guard let timeout = Int(p["timeout"] ?? "300"), (1...1200).contains(timeout) else {
      throw LoomError("Invalid timeout")
    }
    let started = launchTurn(
      conversation: conversation, question: question, request: request, access: access,
      timeout: timeout, retryOf: p["retry"], modelChange: change,
      interactive: p["interactive"] == "1", env: env, queuedID: nil,
      onAdmitted: { id in try self.remember("run.start", p, id) })
    return try started.wait()
  }

  func dispatch(_ method: String, _ p: Fields, env: LaunchEnvironment?) throws -> Any {
    if method.hasPrefix("terminal.") { return try terminals.dispatch(method, p, environment: env) }
    func agent() throws -> Agent {
      guard let a = Agent(rawValue: p["agent"] ?? "") else { throw LoomError("Unknown agent") }
      return a
    }
    func kind() throws -> Kind {
      guard let k = Kind(rawValue: p["kind"] ?? "") else {
        throw LoomError("Unknown conversation kind")
      }
      return k
    }
    switch method {
    case "acp.discover":
      return ACPLauncher.presets.compactMap { key, command, args -> Fields? in
        guard let a = Agent(rawValue: "acp." + key),
          a.locate(path: nil, environment: env ?? db.environment, command: command) != nil
        else { return nil }
        return [
          "key": key, "command": command,
          "arguments": String(decoding: (try? JSONEncoder().encode(args)) ?? Data(), as: UTF8.self),
        ]
      }
    case "acp.register":
      let arguments = try JSONDecoder().decode([String].self, from: Data(p.field("arguments").utf8))
      return try db.registerACP(
        key: p.field("key"), command: p.field("command"), arguments: arguments,
        env: env ?? db.environment
      ).rawValue
    case "project.list": return try wireValue(db.projects())
    case "agent.list":
      return try db.registeredAgents().map { a -> Fields in
        let s = try db.agentSettings(a, snapshot: env)
        var fields = ["agent": a.rawValue, "enabled": s.enabled ? "1" : "0"]
        if let acp = s.acp {
          fields["acp"] = String(decoding: try JSONEncoder().encode(acp), as: UTF8.self)
        }
        fields["path"] = s.path
        fields["model"] = s.model
        fields["resolved"] = s.resolvedPath
        return fields
      }
    case "agent.doctor": return try db.agentSettings(agent(), snapshot: env).diagnostics()
    case "agent.testModel": return try db.agentSettings(agent(), snapshot: env).testModel()
    case "acp.models":
      let settings = try db.agentSettings(agent(), snapshot: env)
      guard let acp = settings.acp else { throw LoomError("ACP backend required") }
      return try acp.models(
        agent: settings.agent, executable: settings.executable(), snapshot: settings.environment)
    case "agent.models":
      // Older clients send no agent and mean OpenCode.
      let settings = try db.agentSettings(p["agent"] == nil ? .opencode : agent(), snapshot: env)
      return try settings.agent == .codex ? settings.codexModels() : settings.openCodeModels()
    case "conversation.list": return try wireValue(db.conversations(kind()))
    case "conversation.get": return try wireValue(db.conversation(p.field("id")))
    case "conversation.status":
      let filter = try p["kind"].map { _ in try kind() }
      return try wireValue(db.statuses(filter, pending: broker.pending))
    case "conversation.read":
      // Idempotent and forward-only by itself, so it needs no receipt.
      try db.markRead(p.field("id"), turn: p.field("turn"))
      return true
    case "turn.recent":
      guard let limit = Int(p["limit"] ?? "8") else { throw LoomError("Invalid history limit") }
      return try wireValue(db.recent(p.field("id"), before: p["before"], limit: limit))
    case "turn.snapshot":
      let snapshot = try db.snapshot(p.field("id"))
      guard let offset = Int(p["offset"] ?? "0"), offset >= 0 else {
        throw LoomError("Invalid snapshot offset")
      }
      return try wireValue(SnapshotResponse(snapshot, offset: offset))
    case "turn.list":
      let id = try p.field("id")
      guard let offset = Int(p["offset"] ?? "0"), offset >= 0 else {
        throw LoomError("Invalid history cursor")
      }
      _ = try db.conversation(id)
      let slice = try db.turnSlice(id, offset: offset, limit: 8)
      var bytes = 0
      var page = [Turn]()
      for turn in slice {
        bytes += try JSONEncoder().encode(turn).count
        if !page.isEmpty && bytes > wireLimit / 2 { break }
        page.append(turn)
      }
      return try wireValue(page)
    case "turn.logs": return try wireValue(db.diagnostics(p.field("id")))
    case "queue.list": return try wireValue(db.queuedTurns(p.field("conversation")))
    case "research.citations": return try wireValue(db.citations(p.field("id")))
    case "research.source":
      let id = try p.field("id")
      guard let ref = try db.citations(id).first(where: { $0.id == p["reference"] }) else {
        throw LoomError("Unknown citation")
      }
      return try wireValue(db.source(id, citation: ref))
    case "revision": return try instanceID + db.revision()
    case "permit.list":
      if let client = p["client"] {
        commands.withLock {
          let now = ProcessInfo.processInfo.systemUptime
          clients = clients.filter { $0.value > now }
          clients[client] = now + 3
        }
      }
      return try wireValue(broker.pending)
    case "run.subscribe":
      let id = try p.field("id")
      guard let seq = Int(p["afterSeq"] ?? "0") else { throw LoomError("Invalid cursor") }
      return try wireValue(nextPage(id, after: seq, details: p["details"] == "1"))
    case "runtime.info":
      return ["pid": String(getpid()), "profile": db.root.path, "socket": socketPath]
    default: break
    }
    var dispatchConversation: String?
    let output: Any = try commands.withLock {
      if method == "run.start" { return try start(p, env: env) }
      return try db.transaction {
        if let result = try receipt(method, p) { return result }
        let result: Any
        switch method {
        case "acp.backend":
          let name = try p.field("backend")
          guard ["acp", "run"].contains(name) else { throw LoomError("Choose acp or run") }
          try db.rows(
            "INSERT INTO agent_backends VALUES('opencode',?) ON CONFLICT(agent) DO UPDATE SET backend=excluded.backend",
            [name])
          result = true
        case "project.add": result = try wireValue(db.register(p.field("path")))
        case "conversation.new":
          result = try wireValue(
            db.create(kind(), project: p["project"], agent: agent(), model: p["model"]))
        case "research.new":
          result = try wireValue(
            db.researchForRequest(
              p.field("request"), question: p.field("question"), project: p["project"],
              agent: agent(), model: p["model"]))
        case "agent.save":
          try db.saveAgent(
            agent(), enabled: p["enabled"] == "1", path: p["path"], model: p["model"])
          result = true
        case "run.stop":
          let id = try p.field("id")
          guard let row = try db.rows("SELECT conversation FROM turns WHERE id=?", [id]).first,
            let conversation = row[0]
          else {
            throw LoomError("Unknown run")
          }
          runs[id]?.cancel()
          _ = try db.pauseQueue(conversation, reason: "当前回合已停止，队列已暂停")
          result = true
        case "queue.enqueue":
          let conversation = try p.field("conversation")
          let question = try p.field("question")
          let request = try p.field("request")
          let access: AccessMode? =
            p["access"].flatMap(AccessMode.init(rawValue:))
            ?? p["write"].map { $0 == "1" ? .ask : .read }
          let change = try ChatModelChange.parse(p)
          let attachments: [String] = try p["attachments"].map {
            try JSONDecoder().decode([String].self, from: Data($0.utf8))
          } ?? []
          let hasRunningRow =
            !(try db.rows(
              "SELECT 1 FROM turns WHERE conversation=? AND status='running' LIMIT 1", [conversation]
            )).isEmpty
          let isRunning = conversationRuns[conversation] != nil || hasRunningRow
          var shouldPause = p["paused"] == "1"
          var pauseNotice: String? = nil
          if !isRunning && !shouldPause {
            if let lastStatus = try db.rows(
              "SELECT status FROM turns WHERE conversation=? ORDER BY rowid DESC LIMIT 1",
              [conversation]
            ).first?[0], lastStatus != "completed" {
              shouldPause = true
              pauseNotice = "上一回合未完成，请确认后继续发送"
            }
          }
          let item = try db.enqueueTurn(
            conversation, question: question, request: request, access: access,
            modelChange: change, attachments: attachments, paused: shouldPause, notice: pauseNotice)
          if let env { lastEnvironment[conversation] = env }
          if p["interactive"] == "1" { lastInteractive[conversation] = true }
          if !isRunning && item.state == .queued && p["defer"] != "1" {
            dispatchConversation = conversation
          }
          result = try wireValue(item)
        case "queue.update":
          let id = try p.field("id")
          let access = p["access"].flatMap(AccessMode.init(rawValue:))
          let change: ChatModelChange??
          if p["clearModel"] == "1" {
            change = .some(nil)
          } else if p["expectedModel"] != nil || p["nextModel"] != nil {
            change = .some(try ChatModelChange.parse(p))
          } else {
            change = nil
          }
          let attachments: [String]? = try p["attachments"].map {
            try JSONDecoder().decode([String].self, from: Data($0.utf8))
          }
          let resume = p["resume"] == "1"
          let updated = try db.updateQueuedTurn(
            id, question: p["question"], access: access, modelChange: change,
            attachments: attachments, resume: resume)
          if let env { lastEnvironment[updated.conversation] = env }
          if p["interactive"] == "1" { lastInteractive[updated.conversation] = true }
          if resume && conversationRuns[updated.conversation] == nil && p["defer"] != "1" {
            dispatchConversation = updated.conversation
          }
          result = try wireValue(updated)
        case "queue.cancel":
          let removed = try db.cancelQueuedTurn(p.field("id"))
          result = try wireValue(removed)
        case "queue.resume":
          let conversation = try p.field("conversation")
          let items = try db.resumeQueue(conversation)
          if let env { lastEnvironment[conversation] = env }
          if p["interactive"] == "1" { lastInteractive[conversation] = true }
          if conversationRuns[conversation] == nil && p["defer"] != "1" {
            dispatchConversation = conversation
          }
          result = try wireValue(items)
        case "permit.answer":
          let id = try p.field("id")
          let allow = p["allow"] == "1"
          if let item = broker.pending.first(where: { $0.id.uuidString == id }) {
            result = broker.answer(item, allow: allow).rawValue
          } else {
            let row = try db.rows("SELECT delivery,decision FROM approvals WHERE id=?", [id]).first
            if let row, row[0] != "expired", let previous = row[1] {
              result =
                (previous == (allow ? "allow" : "deny")
                ? PermissionAnswer.alreadyAnswered : .conflict).rawValue
            } else {
              result = PermissionAnswer.expired.rawValue
            }
          }
        default: throw LoomError("Unknown runtime method")
        }
        try remember(method, p, result)
        return result
      }
    }
    if let conversation = dispatchConversation {
      scheduleNextQueuedTurn(conversation)
    }
    return output
  }
  private func nextPage(_ id: String, after seq: Int, details: Bool) throws -> EventPage {
    changes.lock()
    defer { changes.unlock() }
    var page = try db.eventPage(id, after: seq, details: details)
    let until = Date(timeIntervalSinceNow: 0.35)
    while page.events.isEmpty && !page.terminal && Date() < until {
      _ = changes.wait(until: until)
      page = try db.eventPage(id, after: seq, details: details)
    }
    return page
  }
  func handle(_ socket: LocalSocket) {
    var id: Any = NSNull()
    do {
      for stage in 0...1 {
        let msg = try socket.receive()
        id = msg["id"] ?? NSNull()
        guard msg["jsonrpc"] as? String == "2.0", id is String || id is NSNumber,
          let method = msg["method"] as? String, let p = msg["params"] as? Fields
        else { throw LoomError("Invalid JSON-RPC request") }
        let result: Any
        if stage == 0 {
          guard method == "hello", p["major"] == "1", let offered = Int(p["frameLimit"] ?? ""),
            offered >= 1024
          else {
            throw LoomError("Incompatible Loom protocol. Update the client and loomd.")
          }
          socket.limit = min(offered, wireLimit)
          result = [
            "major": "1", "profile": db.root.path, "frameLimit": String(socket.limit),
            "capabilities":
              "subscribe,approve,stop,terminal,acp,attention,chatRetry,chatModel,chatTimeline,chatQueue",
          ]
        } else {
          let env = try msg["environment"].map { try wireDecode(LaunchEnvironment.self, $0) }
          result = try dispatch(method, p, env: env)
        }
        try socket.send(["jsonrpc": "2.0", "id": id, "result": result])
      }
    } catch {
      try? socket.send([
        "jsonrpc": "2.0", "id": id,
        "error": ["code": -32000, "message": error.localizedDescription],
      ])
    }
  }
}

public func runDaemon(base: URL? = nil, onCommittedEvent: @escaping (RunEvent) -> Void = { _ in })
  throws
{
  let profile = try DaemonProfile(base: base)
  try DaemonProfile.privateDirectory(profile.root)
  let lease = try Lease(
    profile.root.appendingPathComponent("instance.lock"), busy: "Profile already has an owner")
  try withExtendedLifetime(lease) {
    var stale = stat()
    if lstat(profile.socket, &stale) == 0 {
      guard stale.st_mode & S_IFMT == S_IFSOCK, stale.st_uid == geteuid() else {
        throw LoomError("A different file occupies the runtime socket path.")
      }
      let existing = loom_socket_connect(profile.socket)
      if existing >= 0 {
        close(existing)
        throw LoomError("Profile already has a listener")
      }
      guard errno == ECONNREFUSED || errno == ENOENT else {
        throw LoomError("Cannot verify stale socket")
      }
      unlink(profile.socket)
    }
    let host = try DaemonHost(
      profile.openStore(), socketPath: profile.socket, onCommit: onCommittedEvent)
    let fd = loom_socket_listen(profile.socket)
    guard fd >= 0 else { throw LoomError("Cannot listen on private runtime socket") }
    var original = stat()
    guard lstat(profile.socket, &original) == 0 else {
      close(fd)
      throw LoomError("Runtime socket disappeared")
    }
    defer {
      close(fd)
      var current = stat()
      if lstat(profile.socket, &current) == 0 && current.st_ino == original.st_ino {
        unlink(profile.socket)
      }
    }
    while FileManager.default.fileExists(atPath: profile.root.path) {
      var check = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
      guard poll(&check, 1, 1000) > 0 else { continue }
      let peer = loom_socket_accept(fd)
      if peer >= 0 {
        DispatchQueue.global(qos: .userInitiated).async { host.handle(LocalSocket(peer)) }
      }
    }
  }
}
