import Foundation

// Turn lifecycle in Store: validates input, takes the conversation lease, runs the agent
// through the runtime, journals events and records the finished turn.

extension Store {
  func validateInput(question: String, request: String) throws {
    guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      question.utf8.count <= 65536, !question.contains("\0"), !request.isEmpty,
      request.utf8.count <= 256
    else { throw LoomError("Invalid or oversized input") }
  }

  static func replayPrompt(_ question: String, prior: [Turn], chatRetry: Bool) -> String {
    // Skip entire chains of unsuccessful attempts before applying the history budget.
    // The real last turn is still used to decide whether native resume is safe.
    let recent = prior.reversed().lazy.filter { !chatRetry || $0.status == "completed" }.prefix(8)
    guard !recent.isEmpty else { return question }
    let turns = recent.reversed().map {
      "User: \($0.question.prefix(1500))\nAssistant: \($0.answer.prefix(2500))"
    }
    return "Selected earlier turns (bounded history):\n" + turns.joined(separator: "\n")
      + "\nCurrent user question:\n" + question
  }

  /// Run on a worker thread. The calling host owns cancellation and receives committed events only.
  @discardableResult public func send(
    _ id: String, question: String, request: String = UUID().uuidString,
    allowWrite: Bool = false, access: AccessMode? = nil,
    cancellation: Cancellation = Cancellation(),
    timeout: TimeInterval = 300, approvals: PermissionBroker? = nil, retryOf: String? = nil,
    modelChange: ChatModelChange? = nil,
    environmentOverride: LaunchEnvironment? = nil, runID: String = UUID().uuidString,
    onStarted: ((String) throws -> Void)? = nil,
    emit: @escaping (RunEvent) -> Void = { _ in }
  ) throws -> Turn {
    let c = try conversation(id)
    try validateInput(question: question, request: request)
    let access = access ?? (allowWrite ? .ask : .read)
    let allowWrite = access.writable
    guard c.kind == .chat || !allowWrite else { throw LoomError("Research is read-only") }
    guard c.agent.supports(access) || access == .read else {
      throw LoomError("\(c.agent.name) 不支持「\(access.rawValue)」权限模式。")
    }
    if c.agent.isCustomACP && (!allowWrite || c.kind != .chat) {
      throw LoomError("通用 ACP 启动器使用自己的工具权限。请在 Chat 中明确允许本回合编辑。")
    }
    func existing() throws -> Turn? {
      guard var found = try self.turnSlice(id, offset: 0, limit: 1, request: request).first else {
        return nil
      }
      if found.status == "running", try recoverIfAbandoned(c),
        let recovered = try turnSlice(id, offset: 0, limit: 1, run: found.id).first
      {
        found = recovered
      }
      guard found.question == question else {
        throw LoomError("Request ID already used for another question")
      }
      emit(RunEvent("existing", found.id, found.status))
      return found
    }
    if let found = try existing() { return found }
    let owner: Lease
    do { owner = try lease(c) } catch {
      if let found = try existing() { return found }
      throw error
    }
    return try withExtendedLifetime(owner) {
      try recover(id)
      if let found = try existing() { return found }
      let original = try conversation(id)
      let last = try turnSlice(id, offset: 0, limit: 1, newest: true).first
      let chatRetry = original.kind == .chat && retryOf != nil
      if let retryOf {
        guard let last, last.id == retryOf, last.question == question,
          chatRetry
            ? ["failed", "cancelled", "interrupted", "timedOut"].contains(last.status)
            : !["completed", "running"].contains(last.status)
        else { throw LoomError("Retry no longer matches the last failed question") }
      }
      let settings = try agentSettings(original.agent, snapshot: environmentOverride)
      let current = try applying(modelChange, to: original, defaultModel: settings.model)
      let modelChanged = current.model != original.model
      let executable = try settings.executable()
      let cwd = try directory(current)
      // A bot's turn sees its latest SOUL / USER / MEMORY files.
      refreshBotContext(conversation: id)
      var loomSetup = current.agent == .loom
        ? try loomAgentSetup(model: current.model, agentDefault: settings.model,
          environment: settings.environment, project: cwd) : nil
      // Loom Agent expands `/skill:name` and prompt templates before the model sees the text;
      // the turn keeps what the user typed.
      let expansion = loomSetup.flatMap {
        LoomResources.expand(question, skills: $0.skills, prompts: $0.prompts)
      }
      let agentQuestion = expansion?.text ?? question
      let typed = question.trimmingCharacters(in: .whitespacesAndNewlines)
      if loomSetup != nil, typed == "/compact" || typed.hasPrefix("/compact ") {
        loomSetup?.compactRequest = String(typed.dropFirst(8)).trimmingCharacters(in: .whitespaces)
      }
      let run = runID
      // Bind native handles to the selected launcher so changing the executable replays Loom history.
      let permission = access.binding + ":"
      let configuration = try RuntimeConfiguration(
        conversation: current, directory: cwd, executable: executable,
        snapshot: settings.environment, access: access, acp: settings.acp)
      let mode = configuration.binding
      let oldMode = permission + Data(executable.path.utf8).base64EncodedString() + ":"
      let native = current.native.flatMap {
        if $0.hasPrefix(mode) { return String($0.dropFirst(mode.count)) }
        guard settings.acp == nil else { return nil }
        if $0.hasPrefix(oldMode) { return String($0.dropFirst(oldMode.count)) }
        // Existing unbound handles predate configurable paths. Keep them for auto-discovery only.
        if settings.path == nil && $0.hasPrefix(permission) {
          let legacy = String($0.dropFirst(permission.count))
          if !legacy.contains(":") { return legacy }
        }
        return nil
      }
      // A model change invalidates legacy native handles too, even without a live process.
      let candidate = !modelChanged && last?.status == "completed" ? native : nil
      let session = runtime.startOrResume(
        id, configuration: configuration.live, previousRun: last?.id, native: candidate)
      defer { runtime.end(id) }
      let resume = session.configurationChanged ? nil : candidate
      let prior = Array(try turnSlice(id, offset: 0, limit: 8, newest: true,
        completedOnly: chatRetry || modelChanged, contextOnly: true).reversed())
      func preparedPrompt(replay: Bool) -> String {
        let prompt = replay
          ? Self.replayPrompt(agentQuestion, prior: prior, chatRetry: chatRetry || modelChanged)
          : agentQuestion
        return c.kind == .research ? researchPrompt(prompt, hasProject: c.project != nil) : prompt
      }
      try transaction {
        try rows(
          "INSERT INTO turns(id,conversation,request,question,status) VALUES(?,?,?,?,'running')",
          [run, id, request, question])
        if modelChanged {
          try rows("UPDATE conversations SET model=?,native=NULL WHERE id=?", [current.model, id])
        }
        try rows(
          "INSERT INTO turn_attempts(turn,retryOf,requestedModel,modelChanged) VALUES(?,?,?,?)",
          [run, retryOf, current.model, modelChanged ? "1" : "0"])
        try startMetrics(run)
        try onStarted?(run)
        try rows(
          "INSERT INTO events VALUES(?,?,?)",
          [
            run, "started",
            "\(c.agent.rawValue) · \(access.label) · \(resume == nil ? "new/replay":"native resume")",
          ])
        try rows(
          "INSERT INTO events VALUES(?,?,?)",
          [
            run, "environment", settings.environmentSource + " · executable=" + settings.pathSource,
          ])
        if let used = expansion?.used {
          try rows(
            "INSERT INTO events VALUES(?,?,?)",
            [run, "runtime", "\(used.kind == .skill ? "skill" : "prompt") /\(used.kind == .skill ? "skill:" : "")\(used.name) · \(used.source)"])
        }
        try rows(
          "UPDATE conversations SET title=? WHERE id=? AND title=''",
          [ConversationTitle.from(question), id])
        // Continuing an archived conversation brings it back to the list.
        try rows("UPDATE conversation_meta SET archived=0 WHERE conversation=? AND archived=1", [id])
      }
      emit(RunEvent("started", run, resume != nil ? "native" : (last == nil ? "new" : "replay")))
      let checkpointed = allowWrite && current.kind == .chat
      if checkpointed, let note = beginCheckpoint(run, conversation: current, directory: cwd) {
        try rows("INSERT INTO events VALUES(?,?,?)", [run, "runtime", note])
      }
      var pending = ""
      var byteCount = 0
      var toolCount = 0
      var recorder = ToolRecorder()
      var planBytes = 0
      var hasContent = false
      // Text resuming after a tool must not run into the previous sentence.
      var afterTool = false
      var lastCharacter: Character?
      var state = "completed"
      var detail = ""
      var nextNative: String?
      var reportedModel: String?
      var lastFlush = ProcessInfo.processInfo.systemUptime
      func flush() throws {
        guard !pending.isEmpty else { return }
        try transaction {
          try rows("UPDATE turns SET answer=answer||? WHERE id=?", [pending, run])
          if recordsRunJournal {
            try rows(
              "INSERT INTO journal SELECT ?,COALESCE(MAX(seq),0)+1,'textDelta',? FROM journal WHERE run=?",
              [run, pending, run])
          }
        }
        emit(RunEvent("textDelta", run, pending))
        pending = ""
        lastFlush = ProcessInfo.processInfo.systemUptime
      }
      let deadline = ProcessInfo.processInfo.systemUptime + timeout
      let channel = TurnPermissions(
        run: run, conversation: current, broker: allowWrite ? approvals : nil,
        cancellation: cancellation, deadline: deadline
      ) { request, state, allow in
        if state != "decided" { try flush() }
        try self.recordApproval(request, state, allow)
        // User answers may arrive on another thread; all stream callbacks run on the protocol worker.
        if state != "decided" {
          emit(
            RunEvent(
              "approval", run,
              [request.id.uuidString, request.tool, state, allow.map { $0 ? "allow" : "deny" }]
                .compactMap { $0 }.joined(separator: " · ")))
        }
      }
      do {
        if cancellation.isCancelled { throw Stop.cancelled }
        let call = AgentCall(
          c: current, snapshot: settings.environment, executable: executable, directory: cwd,
          prompt: preparedPrompt(replay: resume == nil),
          replayPrompt: { preparedPrompt(replay: true) }, access: access, resume: resume,
          cancellation: cancellation, deadline: deadline, permissions: channel,
          acpLauncher: settings.acp, loom: loomSetup,
          steering: loomSetup == nil ? nil : { session.takeSteering(closing: $0) },
          tick: { if ProcessInfo.processInfo.systemUptime - lastFlush >= 0.06 { try flush() } }
        ) { update in
          switch update {
          case .runtime(let status):
            try self.rows("INSERT INTO events VALUES(?,?,?)", [run, "runtime", status])
            emit(RunEvent("runtime", run, status))
          case .model(let name):
            if !name.isEmpty, name.utf8.count <= 160,
              name.rangeOfCharacter(from: .controlCharacters) == nil
            {
              reportedModel = name
            }
          case .usage(let usage):
            try self.recordUsage(run, usage)
          case .replay(let reason):
            try flush()
            recorder.newAttempt()
            detail = reason
            try self.rows("INSERT INTO events VALUES(?,?,?)", [run, "contextRebuilt", reason])
            emit(RunEvent("contextRebuilt", run, reason))
          case .text(var text):
            if afterTool, let last = lastCharacter, !last.isWhitespace,
              let first = text.first, !first.isWhitespace
            {
              text = "\n\n" + text
            }
            if let last = text.last {
              afterTool = false
              lastCharacter = last
            }
            byteCount += text.utf8.count
            guard byteCount <= 2_000_000 else { throw LoomError("Answer exceeded output budget") }
            pending += text
            hasContent = hasContent || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if pending.utf8.count >= 2048 { try flush() }
          case .steer(let text):
            try flush()
            // Shown in the answer where it joined, and kept for replayed context.
            let quoted = text.split(separator: "\n", omittingEmptySubsequences: false)
              .map { "> " + $0 }.joined(separator: "\n")
            pending += (lastCharacter == nil ? "" : "\n\n") + "> **引导**\n" + quoted + "\n\n"
            afterTool = false
            lastCharacter = "\n"
            try flush()
            try self.rows("INSERT INTO events VALUES(?,?,?)", [run, "steer", text])
            emit(RunEvent("steer", run, text))
          case .plan(let text):
            guard ToolRecorder.safe(text), planBytes + text.utf8.count <= 16384 else { break }
            try flush()
            planBytes += text.utf8.count
            try self.rows("INSERT INTO events VALUES(?,?,?)", [run, "plan", text])
            emit(RunEvent("plan", run, text))
          case .tool(let event, let update):
            afterTool = true
            try flush()
            toolCount += 1
            guard toolCount <= 4096 else { throw LoomError("Tool event budget exceeded") }
            let recorded = recorder.record(update, root: cwd)
            try self.recordTool(run, type: event, label: recorded.label, tool: recorded.event)
            emit(RunEvent(event, run, recorded.label))
          }
        }
        if loomSetup != nil { session.openSteering() }
        defer { session.closeSteering() }
        nextNative = try session.send(call)
        guard !channel.hasPending else {
          throw LoomError("Agent ended with an unresolved approval")
        }
        guard hasContent else { throw LoomError("Agent returned an empty answer") }
      } catch Stop.cancelled {
        state = "cancelled"
        detail = "Stopped by user"
      } catch Stop.agentCancelled {
        state = "cancelled"
        detail = "Agent cancelled the turn"
      } catch Stop.timeout {
        state = "timedOut"
        detail = "Run timed out"
      } catch Stop.disconnected {
        state = "interrupted"
        detail = "Agent disconnected before completion"
      } catch {
        state = "failed"
        detail = error.localizedDescription
      }
      if state != "completed" { session.close() }
      try channel.finish()
      try flush()
      if checkpointed, let note = finishCheckpoint(run, conversation: current, directory: cwd) {
        try rows("INSERT INTO events VALUES(?,?,?)", [run, "runtime", note])
      }
      var references = [CheckedReference]()
      if state == "completed", c.kind == .research {
        let answer = try rows("SELECT answer FROM turns WHERE id=?", [run]).first?[0] ?? ""
        references = checkReferences(answer: answer, conversation: c)
      }
      try transaction {
        // A storage failure during approval dispatch can leave an unsent decision.
        // Close it with the turn; preserve any uncertain pipe write for diagnostics.
        try rows(
          "UPDATE approvals SET delivery='expired' WHERE turn=? AND delivery IN ('requested','decided')",
          [run])
        try saveReferences(references, for: run)
        try rows("INSERT INTO events VALUES(?,?,?)", [run, "finished", state])
        try rows("UPDATE turns SET status=?,detail=? WHERE id=?", [state, detail, run])
        if let reportedModel {
          try rows("UPDATE turn_attempts SET reportedModel=? WHERE turn=?", [reportedModel, run])
        }
        try finishMetrics(run, errorKind: state == "failed" ? ErrorKind.of(detail) : nil)
        try rows(
          "UPDATE conversations SET native=? WHERE id=?",
          [state == "completed" ? nextNative.map { mode + $0 } : nil, id])
      }
      if state == "completed", let nextNative, current.agent.supportsLiveSession {
        session.nativeID = nextNative
        runtime.park(session, id: id, configuration: configuration.live, run: run)
      }
      emit(RunEvent("finished", run, state))
      guard let result = try turnSlice(id, offset: 0, limit: 1, run: run).first else { throw LoomError("Run missing from history") }
      return result
    }
  }
}
