import Foundation

// Typed client API over loomd's JSON-RPC wire (see DaemonWire): projects, conversations,
// history, turns, approvals, statuses and runtime info. Used by both the App and the CLI.

extension DaemonClient {
  public func info() throws -> [String: String] { try rpc("runtime.info") }
  /// loomd's version; nil for a loomd older than version reporting.
  public func runtimeVersion() throws -> LoomVersion? { LoomVersion(fields: try info()) }
  /// Asks loomd to exit once no turn, queued turn, approval or (unless `closeTerminals`)
  /// live terminal depends on it, so the bundled newer loomd takes over. Returns what it
  /// is still waiting for: `turns`, `queued`, `approvals`, `terminals`.
  public func restartWhenIdle(closeTerminals: Bool = false) throws -> [String: Int] {
    let reply: [String: String] = try rpc(
      "runtime.restartWhenIdle", closeTerminals ? ["terminals": "close"] : [:],
      requiring: ["restartWhenIdle"])
    return reply.compactMapValues(Int.init)
  }
  public func revision() throws -> String { try rpc("revision") }
  public func projects() throws -> [Project] { try rpc("project.list") }
  public func register(_ path: String, request: String = UUID().uuidString) throws -> Project {
    try rpc(
      "project.add",
      ["path": URL(fileURLWithPath: path).standardizedFileURL.path, "request": request])
  }
  public func create(
    _ kind: Kind, project: String?, agent: Agent, model: String? = nil,
    request: String = UUID().uuidString
  ) throws -> Conversation {
    var p = ["kind": kind.rawValue, "agent": agent.rawValue, "request": request]
    p["project"] = project
    p["model"] = model
    return try rpc("conversation.new", p)
  }
  public func researchForRequest(
    _ request: String, question: String, project: String?, agent: Agent, model: String?
  ) throws -> Conversation {
    var p = ["question": question, "agent": agent.rawValue, "request": request]
    p["project"] = project
    p["model"] = model
    return try rpc("research.new", p)
  }
  public func conversations(_ kind: Kind) throws -> [Conversation] {
    try rpc("conversation.list", ["kind": kind.rawValue])
  }
  public func conversation(_ id: String) throws -> Conversation {
    try rpc("conversation.get", ["id": id])
  }
  /// Conversations with what each needs from the user; both kinds when `kind` is nil.
  public func statuses(_ kind: Kind? = nil) throws -> [ConversationStatus] {
    try rpc("conversation.status", kind.map { ["kind": $0.rawValue] } ?? [:])
  }
  public func markRead(_ conversation: String, turn: String) throws {
    let _: Bool = try rpc("conversation.read", ["id": conversation, "turn": turn])
  }
  public func history(_ id: String) throws -> [Turn] {
    var turns = [Turn]()
    while true {
      let page: [Turn] = try rpc("turn.list", ["id": id, "offset": String(turns.count)])
      guard !page.isEmpty else { return turns }
      turns.append(contentsOf: page)
    }
  }
  public func diagnostics(_ id: String) throws -> [RunEvent] { try rpc("turn.logs", ["id": id]) }
  public func citations(_ id: String) throws -> [Citation] {
    try rpc("research.citations", ["id": id])
  }
  public func source(_ id: String, citation: Citation) throws -> SourceExcerpt {
    try rpc("research.source", ["id": id, "reference": citation.id])
  }
  public func saveAgent(_ agent: Agent, enabled: Bool, path: String?, model: String?) throws {
    var p = ["agent": agent.rawValue, "enabled": enabled ? "1" : "0", "request": UUID().uuidString]
    p["path"] = path
    p["model"] = model
    let _: Bool = try rpc("agent.save", p)
  }
  public func localAgents() throws -> [LocalAgentSettings] {
    let env = environment
    let rows: [Fields] = try rpc("agent.list", env: env)
    return try rows.map {
      guard let agent = Agent(rawValue: $0["agent"] ?? "") else { throw LoomError("Unknown agent") }
      let acp = try $0["acp"].map {
        try JSONDecoder().decode(ACPLauncher.self, from: Data($0.utf8))
      }
      return LocalAgentSettings(
        acp: acp, environment: env, agent: agent, enabled: $0["enabled"] == "1", path: $0["path"],
        model: $0["model"], resolvedPath: $0["resolved"])
    }
  }
  public func agentSettings(_ agent: Agent) throws -> LocalAgentSettings {
    guard let s = try localAgents().first(where: { $0.agent == agent }) else {
      throw LoomError("Unknown agent")
    }
    return s
  }
  public func diagnose(_ agent: Agent) throws -> [String: String] {
    try rpc("agent.doctor", ["agent": agent.rawValue], env: environment)
  }
  public func testModel(_ agent: Agent) throws -> String {
    try rpc("agent.testModel", ["agent": agent.rawValue], env: environment)
  }
  public func models(_ agent: Agent) throws -> [String] {
    let config = try agentSettings(agent)
    if config.acp != nil {
      return try rpc("acp.models", ["agent": agent.rawValue], env: environment)
    }
    switch agent {
    case .opencode, .codex: return try rpc("agent.models", ["agent": agent.rawValue], env: environment)
    // Claude Code has no listing command; `--model` takes these aliases or a full model name.
    case .claude: return ["fable", "opus", "sonnet", "haiku"]
    case .loom:
      return try rpc("agent.models", ["agent": agent.rawValue], env: environment, requiring: ["providers"])
    default: throw LoomError("此 Agent 未提供模型列表。")
    }
  }
  public func openCodeModels() throws -> [String] { try rpc("agent.models", env: environment) }
  public func pending(client: String? = nil) throws -> [PermissionRequest] {
    try rpc("permit.list", client.map { ["client": $0] } ?? [:])
  }
  @discardableResult public func answer(
    _ id: String, allow: Bool, remember: Bool = false, request: String = UUID().uuidString
  ) throws -> PermissionAnswer {
    var fields = ["id": id, "allow": allow ? "1" : "0", "request": request]
    if remember { fields["remember"] = "1" }
    return try rpc("permit.answer", fields, requiring: remember ? ["approveSession"] : [])
  }
  /// Add a message to a running Loom Agent turn; it joins before the next model request.
  /// Throws when the turn already ended or the agent cannot be steered.
  public func steer(_ run: String, text: String) throws {
    let _: Bool = try rpc(
      "run.steer", ["id": run, "text": text, "request": UUID().uuidString], requiring: ["steer"])
  }
  /// With `states`, each file also says whether it still has the turn's version.
  public func changes(_ turn: String, path: String? = nil, states: Bool = false) throws -> TurnChanges {
    var fields = ["id": turn]
    if states { fields["states"] = "1" }
    if let path { fields["path"] = path }
    return try rpc("turn.changes", fields, requiring: ["checkpoint"])
  }
  public func stop(_ run: String, request: String = UUID().uuidString) throws {
    let _: Bool = try rpc("run.stop", ["id": run, "request": request])
  }
  public func queuedTurns(_ conversation: String) throws -> [QueuedTurn] {
    try rpc("queue.list", ["conversation": conversation], requiring: ["chatQueue"])
  }
  @discardableResult
  public func enqueueTurn(
    _ conversation: String, question: String, request: String = UUID().uuidString,
    access: AccessMode? = nil, modelChange: ChatModelChange? = nil,
    attachments: [String] = [], interactive: Bool = false, deferDispatch: Bool = false
  ) throws -> QueuedTurn {
    var p: Fields = [
      "conversation": conversation,
      "question": question,
      "request": request,
      "interactive": interactive ? "1" : "0",
    ]
    if let access {
      p["write"] = access.writable ? "1" : "0"
      p["access"] = access.rawValue
    }
    if deferDispatch { p["defer"] = "1" }
    if !attachments.isEmpty {
      p["attachments"] = String(decoding: try JSONEncoder().encode(attachments), as: UTF8.self)
    }
    var required: Set<String> = ["chatQueue"]
    if let change = modelChange {
      guard change.expected != "", change.target != "" else {
        throw LoomError("模型标识不能为空。")
      }
      required.insert("chatModel")
      p["expectedModel"] = change.expected ?? ""
      p["nextModel"] = change.target ?? ""
    }
    return try rpc("queue.enqueue", p, env: environment, requiring: required)
  }
  @discardableResult
  public func updateQueuedTurn(
    _ id: String, question: String? = nil, access: AccessMode? = nil,
    modelChange: ChatModelChange?? = nil, attachments: [String]? = nil,
    resume: Bool = false, interactive: Bool = false, request: String = UUID().uuidString
  ) throws -> QueuedTurn {
    var p: Fields = ["id": id, "request": request]
    if let question { p["question"] = question }
    if let access { p["access"] = access.rawValue }
    if let attachments {
      p["attachments"] = String(decoding: try JSONEncoder().encode(attachments), as: UTF8.self)
    }
    if resume { p["resume"] = "1" }
    if interactive { p["interactive"] = "1" }
    var required: Set<String> = ["chatQueue"]
    if let modelChange {
      if let change = modelChange {
        guard change.expected != "", change.target != "" else {
          throw LoomError("模型标识不能为空。")
        }
        required.insert("chatModel")
        p["expectedModel"] = change.expected ?? ""
        p["nextModel"] = change.target ?? ""
      } else {
        p["clearModel"] = "1"
      }
    }
    return try rpc("queue.update", p, env: environment, requiring: required)
  }
  @discardableResult
  public func cancelQueuedTurn(_ id: String, request: String = UUID().uuidString) throws -> QueuedTurn {
    try rpc("queue.cancel", ["id": id, "request": request], requiring: ["chatQueue"])
  }
  @discardableResult
  public func resumeQueue(
    _ conversation: String, interactive: Bool = false, request: String = UUID().uuidString
  ) throws -> [QueuedTurn] {
    var p: Fields = ["conversation": conversation, "request": request]
    if interactive { p["interactive"] = "1" }
    return try rpc("queue.resume", p, env: environment, requiring: ["chatQueue"])
  }
  public func start(
    _ conversation: String, question: String, request: String = UUID().uuidString,
    allowWrite: Bool = false, access: AccessMode? = nil, interactive: Bool = false,
    timeout: Int? = nil, retryOf: String? = nil, modelChange: ChatModelChange? = nil
  ) throws -> String {
    let access = access ?? (allowWrite ? .ask : .read)
    var p = [
      "conversation": conversation, "question": question, "request": request,
      "write": access.writable ? "1" : "0", "access": access.rawValue,
      "interactive": interactive ? "1" : "0",
    ]
    p["retry"] = retryOf
    // Left out, loomd applies its own default; an older one rejects limits above 20 minutes.
    p["timeout"] = timeout.map(String.init)
    var required = Set<String>()
    if let change = modelChange {
      guard change.expected != "", change.target != "" else {
        throw LoomError("模型标识不能为空。")
      }
      required.insert("chatModel")
      p["expectedModel"] = change.expected ?? ""
      p["nextModel"] = change.target ?? ""
    }
    // Research already supports retry on older daemons. Check Chat on the actual
    // start connection, including any retransmission after a lost response.
    let kind = try retryOf.map { _ in try self.conversation(conversation).kind }
    if kind == .chat { required.insert("chatRetry") }
    return try rpc("run.start", p, env: environment, requiring: required)
  }
  // Each pull reads a consistent high-water mark. The cursor moves only after
  // delivery, so a lost reply can be read again without losing committed bytes.
  public func follow(
    _ run: String, afterSeq: Int = 0, details: Bool = false, tick: () throws -> Void = {},
    onPage: () -> Void = {}, emit: (SequencedEvent) -> Void
  ) throws {
    var cursor = afterSeq
    var gapRetries = 0
    while true {
      try tick()
      var params = ["id": run, "afterSeq": String(cursor)]
      if details { params["details"] = "1" }
      let page: EventPage = try rpc("run.subscribe", params)
      let fresh = page.events.filter { $0.seq > cursor }
      if fresh.enumerated().contains(where: { $0.element.seq != cursor + $0.offset + 1 }) {
        gapRetries += 1
        guard gapRetries <= 2 else {
          throw LoomError("Missing committed event at sequence \(cursor + 1)")
        }
        continue
      }
      gapRetries = 0
      for entry in fresh {
        if entry.event.type == "snapshot",
          let turn = try page.snapshot ?? (details ? snapshot(run).turn : nil)
        {
          emit(SequencedEvent(seq: entry.seq, event: RunEvent("snapshot", run, turn.answer)))
        } else {
          emit(entry)
        }
        cursor = entry.seq
      }
      if !fresh.isEmpty { onPage() }
      if page.terminal { return }
    }
  }
  public func send(
    _ id: String, question: String, request: String, allowWrite: Bool = false,
    access: AccessMode? = nil,
    cancellation: Cancellation, timeout: Int?, approvals: PermissionBroker?,
    waitForApproval: Bool = false, retryOf: String?, emit: (RunEvent) -> Void
  ) throws -> Turn {
    let run = try start(
      id, question: question, request: request, allowWrite: allowWrite, access: access,
      interactive: approvals != nil || waitForApproval, timeout: timeout, retryOf: retryOf)
    var visible = [UUID: PermissionRequest]()
    defer { for r in visible.values { approvals?.dismiss(r) } }
    var stopped = false
    try follow(
      run, details: true,
      tick: {
        if cancellation.isCancelled && !stopped {
          try self.stop(run)
          stopped = true
        }
        guard let approvals else { return }
        let requests = try self.pending().filter { $0.runID == run }
        for r in visible.values where !requests.contains(r) {
          approvals.dismiss(r)
          visible.removeValue(forKey: r.id)
        }
        for r in requests where visible[r.id] == nil {
          visible[r.id] = r
          approvals.present(r, accepting: { !cancellation.isCancelled }) { allow in
            let result = try self.answer(r.id.uuidString, allow: allow)
            guard [.accepted, .alreadyAnswered].contains(result) else {
              throw LoomError(result.rawValue)
            }
          }
        }
      }
    ) { entry in
      var event = entry.event
      event.tool = entry.tool
      emit(event)
    }
    guard let turn = try history(id).first(where: { $0.id == run }) else {
      throw LoomError("Run missing from history")
    }
    return turn
  }
}
