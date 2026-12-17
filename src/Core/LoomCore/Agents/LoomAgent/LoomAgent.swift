import Foundation

/// Everything a Loom Agent turn needs besides the common `AgentCall` fields.
struct LoomAgentSetup {
  let provider: ModelProvider
  let model: String
  let key: String?
  /// `<profile>/loom-agent`: one `LoomSession` JSON file per native session.
  let sessions: URL
  var contextWindow = ModelProvider.defaultContextWindow
  var skills: [AgentResource] = []
  var prompts: [AgentResource] = []
  /// `/compact [focus]` typed by the user; handled by the harness instead of the model.
  var compactRequest: String? = nil
  /// Skill folders the read-only tools may open outside the project.
  var readRoots: [URL] {
    skills.map { URL(fileURLWithPath: $0.path).deletingLastPathComponent() }
  }
}

/// Loom's own harness, after pi's agent loop: send the history and tool list, stream text,
/// run the requested tools (asking the user where the access mode says so), append results
/// and repeat until the model answers without tools.
extension AgentCall {
  static let loomStepLimit = 64
  /// Last resort when summarizing fails: elide old tool outputs past this many characters.
  static let loomContextBudget = 600_000

  func runLoomAgent(_ setup: LoomAgentSetup) throws -> String {
    let client = ModelClient(provider: setup.provider, key: setup.key)
    let env = (try? snapshot.child(c.agent, executable: executable, cwd: directory)) ?? [:]
    let tools = LoomTools(
      root: directory, access: access, environment: env, cancellation: cancellation,
      deadline: deadline, readRoots: setup.readRoots)
    let compactor = LoomCompactor(window: setup.contextWindow)
    // Native session: reload the saved history; otherwise start one from Loom's replay prompt.
    var sessionID = resume ?? UUID().uuidString
    var session = LoomSession()
    if let resume {
      if let saved = Self.loadLoomSession(resume, in: setup.sessions) {
        session = saved
      } else {
        sessionID = UUID().uuidString
        try publish(.replay("Loom Agent 会话记录缺失，已用最近的问答重建上下文"))
      }
    }
    try publish(.runtime("Loom Agent · \(setup.provider.name) · \(setup.model)"))
    try publish(.model(setup.model))
    var total = TurnUsage()
    func add(_ usage: TurnUsage, context: Bool) throws {
      total.input = (total.input ?? 0) + (usage.input ?? 0)
      total.cached = (total.cached ?? 0) + (usage.cached ?? 0)
      total.cacheWrite = (total.cacheWrite ?? 0) + (usage.cacheWrite ?? 0)
      total.output = (total.output ?? 0) + (usage.output ?? 0)
      if let r = usage.reasoning { total.reasoning = (total.reasoning ?? 0) + r }
      if context { total.context = usage.context ?? total.context }
      total.contextWindow = compactor.window
      try publish(.usage(total))
    }
    func compact(_ reason: String, focus: String? = nil) throws -> Bool {
      guard let cut = compactor.cut(session.messages) else { return false }
      let before = LoomCompactor.tokens(session.context)
      let older = Array(session.messages[..<cut])
      let result = try compactor.summarize(
        older, previous: session, focus: focus, client: client, model: setup.model,
        poll: { try checkpoint() })
      session.summary = LoomCompactor.withFiles(result.text, read: result.read, modified: result.modified)
      session.readFiles = result.read
      session.modifiedFiles = result.modified
      session.messages.removeFirst(cut)
      session.compactions += 1
      try add(result.usage, context: false)
      let after = LoomCompactor.tokens(session.context)
      func k(_ n: Int) -> String { String(format: "%.1fk", Double(n) / 1000) }
      try publish(.runtime("context compacted (\(reason)) · ~\(k(before)) → ~\(k(after)) tokens"))
      return true
    }
    // `/compact [focus]`: summarize now, like pi's command; no model turn follows.
    if let focus = setup.compactRequest {
      let done = try !session.messages.isEmpty && compact("manual", focus: focus.isEmpty ? nil : focus)
      try publish(.text(
        done
          ? "已压缩上下文（第 \(session.compactions) 次）。后续对话基于以下摘要和最近的消息：\n\n" + (session.summary ?? "")
          : session.messages.isEmpty
            ? "这个对话还没有可压缩的 Loom Agent 会话。" : "上下文还在保留范围内（约 \(LoomCompactor.tokens(session.messages) / 1000)k token），不需要压缩。"))
      try Self.saveLoomSession(session, id: sessionID, in: setup.sessions)
      return sessionID
    }
    session.messages.append(
      LoomMessage(role: .user, text: resume != nil && session.messages.isEmpty && session.summary == nil
        ? replayPrompt() : prompt))
    var system = loomSystemPrompt(tools: tools)
    if let catalog = LoomResources.catalog(setup.skills) { system += "\n\n" + catalog }
    let systemTokens = system.count / 4
    var finished = false
    var recovered = false
    // Actual prompt size of the last request and how many messages it covered.
    var measured: (tokens: Int, count: Int)?
    for _ in 0..<Self.loomStepLimit {
      // Check before every request: after tool results and before a new prompt, as pi does.
      let projected = measured.map {
        $0.tokens + LoomCompactor.tokens(Array(session.messages.suffix(max(0, session.messages.count - $0.count))))
      } ?? systemTokens + LoomCompactor.tokens(session.context)
      if projected > compactor.threshold {
        do {
          if try compact("threshold") { measured = nil }
        } catch let stop as Stop {
          throw stop
        } catch {
          try publish(.runtime("context compaction failed: \(error.localizedDescription.prefix(160))"))
          Self.elide(&session.messages)
        }
      }
      let reply: ModelReply
      do {
        reply = try client.stream(
          model: setup.model, system: system, messages: session.context, tools: tools.specs,
          onText: { try publish(.text($0)) }, poll: { try checkpoint() })
      } catch let overflow as ContextOverflow {
        // One compact-and-retry, as pi recovers from a provider overflow.
        guard !recovered, try compact("overflow") else { throw overflow }
        recovered = true
        measured = nil
        continue
      }
      if let model = reply.model { try publish(.model(model)) }
      try add(reply.usage, context: true)
      if let input = reply.usage.input { measured = (input, session.messages.count) }
      session.messages.append(
        LoomMessage(
          role: .assistant, text: reply.text, calls: reply.calls.isEmpty ? nil : reply.calls,
          reasoning: reply.calls.isEmpty || reply.reasoning.isEmpty ? nil : reply.reasoning))
      if reply.calls.isEmpty {
        // pi's catch-up poll: a message that arrived while the model answered gets a reply in
        // this turn; otherwise steering closes and the turn ends.
        let late = steering?(true) ?? []
        if late.isEmpty {
          finished = true
          break
        }
        try deliver(late, to: &session)
        continue
      }
      for call in reply.calls {
        let result = try runTool(call, tools: tools)
        session.messages.append(
          LoomMessage(
            role: .tool, text: result.text, callID: call.id, toolName: call.name,
            isError: result.isError))
      }
      // Steering joins after the tool batch, before the next model request.
      try deliver(steering?(false) ?? [], to: &session)
    }
    if !finished {
      try publish(.text("\n\n（已达到单轮 \(Self.loomStepLimit) 次模型调用上限，停在这里。）"))
    }
    try Self.saveLoomSession(session, id: sessionID, in: setup.sessions)
    return sessionID
  }

  private func deliver(_ messages: [String], to session: inout LoomSession) throws {
    for text in messages {
      try publish(.steer(text))
      session.messages.append(LoomMessage(role: .user, text: text))
    }
  }

  /// Between stream lines and while waiting for approvals: deliver answers, honour stop and the
  /// deadline, and let Service flush text.
  private func checkpoint() throws {
    try permissions?.pump()
    if cancellation.isCancelled { throw Stop.cancelled }
    if ProcessInfo.processInfo.systemUptime >= deadline { throw Stop.timeout }
    try tick()
  }

  private func runTool(_ call: LoomToolCall, tools: LoomTools) throws -> LoomTools.Result {
    let args =
      (try? JSONSerialization.jsonObject(with: Data((call.arguments.isEmpty ? "{}" : call.arguments).utf8)))
      as? JSON
    var started = ToolUpdate(key: call.id, name: call.name, state: .running)
    started.command = (args?["command"] as? String)
      ?? (call.name == "Grep" ? (args?["pattern"] as? String).map { "grep " + $0 } : nil)
    started.path = (args?["file_path"] ?? args?["path"]) as? String
    try publish(.tool("toolStarted", started))
    func finish(_ result: LoomTools.Result) throws -> LoomTools.Result {
      var done = ToolUpdate(
        key: call.id, name: call.name, state: result.isError ? .failed : .succeeded)
      done.output = result.stdout
      done.exitCode = result.exitCode
      done.changes = result.changes
      try publish(.tool("toolFinished", done))
      return result
    }
    guard let args else {
      return try finish(.init(text: "Arguments are not a JSON object: \(call.arguments.prefix(200))", isError: true))
    }
    if LoomTools.needsApproval(call.name) {
      guard tools.writable else {
        return try finish(.init(text: "\(call.name) is not available in read-only mode", isError: true))
      }
      var input = args
      if call.name != "Bash" {
        guard let path = args["file_path"] as? String else {
          return try finish(.init(text: "Missing file_path", isError: true))
        }
        let resolved: URL
        do {
          resolved = try tools.resolve(path)
        } catch {
          return try finish(.init(text: error.localizedDescription, isError: true))
        }
        input["file_path"] = resolved.path
      }
      let approvalDetails: JSON =
        call.name == "Bash"
        ? ["cwd": directory.path, "command": (args["command"] as? String) ?? "", "input": input]
        : ["cwd": directory.path, "input": input]
      guard try approve(call, tool: call.name, details: approvalDetails) else {
        return try finish(.init(text: "The user declined this \(call.name) call.", isError: true))
      }
    }
    do {
      return try finish(tools.run(call.name, args))
    } catch let stop as Stop {
      throw stop
    } catch {
      return try finish(.init(text: error.localizedDescription, isError: true))
    }
  }

  /// Ask through Loom's broker and wait for the answer while keeping the turn responsive.
  private func approve(_ call: LoomToolCall, tool: String, details: JSON) throws -> Bool {
    var decision: Bool?
    try ask(id: call.id, tool: tool, details: details) { decision = $0 }
    while decision == nil {
      try checkpoint()
      if decision == nil { Thread.sleep(forTimeInterval: 0.05) }
    }
    return decision ?? false
  }

  private func loomSystemPrompt(tools: LoomTools) -> String {
    let names = tools.specs.map(\.name).joined(separator: ", ")
    var text = """
      You are Loom Agent, a coding agent that runs inside Loom on the user's Mac.
      You work in the project at \(directory.path). Paths are relative to it.
      Available tools: \(names).
      Guidelines:
      - Look before you act: read files and search before editing; prefer Edit for targeted changes.
      - Keep changes minimal and focused on the request; do not reformat unrelated code.
      - \(tools.writable ? "Run builds or tests with Bash when they help verify a change." : "This turn is read-only: answer from what you can read; do not propose running tools you lack.")
      - Answer concisely in the user's language. Cite files as path:line when it helps.
      Today is \(ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])). OS: macOS.
      """
    for name in ["AGENTS.md", "CLAUDE.md"] {
      let url = directory.appendingPathComponent(name)
      guard LoomResources.isContainedRegularFile(url, within: directory) else { continue }
      if let data = try? Data(contentsOf: url), data.count <= 64_000 {
        text += "\n\n# Project instructions (\(name))\n" + String(decoding: data.prefix(16_000), as: UTF8.self)
        break
      }
    }
    return text
  }

  /// Elide the oldest tool outputs until the history fits the budget; the latest exchange stays.
  static func elide(_ history: inout [LoomMessage]) {
    var size = history.reduce(0) { $0 + $1.text.utf8.count + ($1.calls?.reduce(0) { $0 + $1.arguments.utf8.count } ?? 0) }
    guard size > loomContextBudget else { return }
    for i in history.indices.dropLast(6) where history[i].role == .tool && history[i].text.utf8.count > 200 {
      size -= history[i].text.utf8.count
      history[i].text = "[earlier tool output omitted to save context]"
      if size <= loomContextBudget { return }
    }
  }

  static func loadLoomSession(_ id: String, in dir: URL) -> LoomSession? {
    guard id.range(of: #"^[A-Za-z0-9-]{1,64}\z"#, options: .regularExpression) != nil,
      let data = try? Data(contentsOf: dir.appendingPathComponent(id + ".json"))
    else { return nil }
    return try? JSONDecoder().decode(LoomSession.self, from: data)
  }

  static func saveLoomSession(_ session: LoomSession, id: String, in dir: URL) throws {
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var stored = session
    // Keep the file bounded even if a summary could not be made.
    elide(&stored.messages)
    let data = try JSONEncoder().encode(stored)
    let url = dir.appendingPathComponent(id + ".json")
    let tmp = dir.appendingPathComponent(".\(id)-\(UUID().uuidString)")
    guard FileManager.default.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600])
    else { throw LoomError("无法保存 Loom Agent 会话") }
    if FileManager.default.fileExists(atPath: url.path) {
      _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
    } else {
      try FileManager.default.moveItem(at: tmp, to: url)
    }
  }
}
