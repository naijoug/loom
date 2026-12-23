import CryptoKit
import Darwin
import Foundation
import LoomSystem

/// JSON-RPC method table of loomd: maps every wire method (project.*, conversation.*, run.*,
/// queue.*, approval.*, terminal.*, agent.*) onto Store, runtime and terminal calls.

extension DaemonHost {
  func dispatch(_ method: String, _ p: Fields, env: LaunchEnvironment?) throws -> Any {
    if let env, env.source != "fallback" { latestEnvironment = env }
    if let result = try dispatchBotRead(method, p) { return result }
    if let result = try dispatchLibrary(method, p) { return result }
    if let result = try dispatchPlanRead(method, p) { return result }
    if method.hasPrefix("terminal.") {
      if method == "terminal.new" && isClosing { throw Restarting() }
      return try terminals.dispatch(method, p, environment: env)
    }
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
    case "agent.doctor":
      if try agent() == .loom { return try db.loomDiagnostics(environment: env ?? db.environment) }
      return try db.agentSettings(agent(), snapshot: env).diagnostics()
    case "agent.testModel":
      if try agent() == .loom {
        let s = try db.agentSettings(.loom, snapshot: env)
        let setup = try db.loomAgentSetup(model: nil, agentDefault: s.model, environment: s.environment)
        return try db.testProvider(setup.provider.id, model: setup.model, environment: s.environment)
      }
      return try db.agentSettings(agent(), snapshot: env).testModel()
    case "provider.list": return try wireValue(db.providers())
    case "resource.list":
      guard let kind = AgentResource.Kind(rawValue: p["kind"] ?? "") else { throw LoomError("Unknown kind") }
      return try wireValue(db.agentResources(kind, project: p["project"]))
    case "provider.test":
      return try db.testProvider(p.field("id"), model: p["model"], environment: env)
    case "provider.models": return try db.remoteModels(p.field("id"), environment: env)
    case "acp.models":
      let settings = try db.agentSettings(agent(), snapshot: env)
      guard let acp = settings.acp else { throw LoomError("ACP backend required") }
      return try acp.models(
        agent: settings.agent, executable: settings.executable(), snapshot: settings.environment)
    case "agent.models":
      if p["agent"] == "loom" { return try db.loomModels() }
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
    case "conversation.search": return try searchConversations(p)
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
    case "turn.changes": return try wireValue(db.turnChanges(p.field("id"), path: p["path"], states: p["states"] == "1"))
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
        .merging(LoomVersion.current.fields) { a, _ in a }
    case "runtime.restartWhenIdle": return try requestRestart(p)
    default:
      if let result = try dispatchProject(method, p, env: env) { return result }
      if let result = try dispatchWorktree(method, p, env: env) { return result }
    }
    var dispatchConversation: String?
    var cleanup: (() -> Void)?
    let output: Any = try commands.withLock {
      if restart.closing { throw Restarting() }
      if method == "run.start" { return try start(p, env: env) }
      // Like run.start: the turn writes to the database itself, so no surrounding transaction.
      if method == "bot.task.run" { return try runBotTaskRequest(p) }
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
        case "conversation.rename", "conversation.mark", "conversation.delete":
          guard let value = try dispatchConversationWrite(method, p, cleanup: &cleanup) else {
            throw LoomError("Unknown runtime method")
          }
          result = value
        case _ where method.hasPrefix("task."):
          guard let value = try dispatchTaskWrite(method, p) else { throw LoomError("Unknown method") }
          result = value
        case _ where method.hasPrefix("bot."):
          guard let value = try dispatchBotWrite(method, p) else { throw LoomError("Unknown method") }
          result = value
        case "provider.save":
          let provider = try JSONDecoder().decode(
            ModelProvider.self, from: Data(p.field("provider").utf8))
          try db.saveProvider(provider, key: p["key"])
          result = true
        case "resource.create", "resource.import", "resource.remove":
          guard let kind = AgentResource.Kind(rawValue: p["kind"] ?? "") else {
            throw LoomError("Unknown kind")
          }
          switch method {
          case "resource.create":
            result = try db.createAgentResource(kind, name: p.field("name"), description: p["description"])
          case "resource.import":
            result = try wireValue(db.importAgentResource(kind, from: p.field("path")))
          default:
            try db.removeAgentResource(kind, name: p.field("name"))
            result = true
          }
        case "provider.delete":
          let id = try p.field("id")
          if let model = try db.agentSettings(.loom).model, ProviderModel(model)?.provider == id {
            throw LoomError("Loom Agent 的默认模型还在使用这个服务商，请先改掉。")
          }
          try db.deleteProvider(id)
          result = true
        case "agent.save":
          try db.saveAgent(
            agent(), enabled: p["enabled"] == "1", path: p["path"], model: p["model"])
          result = true
        case "run.steer":
          guard try db.steer(run: p.field("id"), text: p.field("text")) else {
            throw LoomError("这一轮已经结束，或当前 Agent 不支持回合中引导。")
          }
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
            result = broker.answer(item, allow: allow, remember: p["remember"] == "1").rawValue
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
    if let cleanup { DispatchQueue.global(qos: .utility).async(execute: cleanup) }
    return output
  }

  func nextPage(_ id: String, after seq: Int, details: Bool) throws -> EventPage {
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
}
