import Foundation

extension Store {
  /// Run on a worker thread. The calling host owns cancellation and receives committed events only.
  @discardableResult public func send(
    _ id: String, question: String, request: String = UUID().uuidString,
    allowWrite: Bool = false, cancellation: Cancellation = Cancellation(),
    timeout: TimeInterval = 300, retryOf: String? = nil,
    emit: @escaping (RunEvent) -> Void = { _ in }
  ) throws -> Turn {
    let c = try conversation(id)
    guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      question.utf8.count <= 65536, !question.contains("\0"), !request.isEmpty,
      request.utf8.count <= 256
    else { throw LoomError("Invalid or oversized input") }
    guard c.kind == .chat || !allowWrite else { throw LoomError("Research is read-only") }
    func existing() throws -> Turn? {
      guard let found = try self.history(id).first(where: { $0.request == request }) else {
        return nil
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
      let current = try conversation(id)
      let cwd = try directory(current)
      let run = UUID().uuidString
      let prior = try history(id)
      if let retryOf {
        guard current.kind == .research, let last = prior.last, last.id == retryOf,
          last.question == question, !["completed", "running"].contains(last.status)
        else { throw LoomError("Retry no longer matches the last failed question") }
      }
      let mode = allowWrite ? "write:" : "read:"
      let native = current.native.flatMap {
        $0.hasPrefix(mode) ? String($0.dropFirst(mode.count)) : nil
      }
      // Rebuild context after interrupted runs or changes in permission.
      let resume = prior.last?.status == "completed" ? native : nil
      var prompt = question
      if resume == nil && !prior.isEmpty {
        let turns = prior.suffix(8).map {
          "User: \($0.question.prefix(1500))\nAssistant: \($0.answer.prefix(2500))"
        }
        prompt =
          "Selected earlier turns (bounded history):\n" + turns.joined(separator: "\n")
          + "\nCurrent user question:\n" + question
      }
      if c.kind == .research { prompt = researchPrompt(prompt, hasProject: c.project != nil) }
      try transaction {
        try rows(
          "INSERT INTO turns(id,conversation,request,question,status) VALUES(?,?,?,?,'running')",
          [run, id, request, question])
        try rows(
          "INSERT INTO events VALUES(?,?,?)",
          [
            run, "started",
            "\(c.agent.rawValue) · \(allowWrite ? "workspace write":"read-only") · \(resume == nil ? "new/replay":"native resume")",
          ])
        try rows(
          "UPDATE conversations SET title=? WHERE id=? AND title=''",
          [String(question.prefix(68)), id])
      }
      emit(RunEvent("started", run, resume != nil ? "native" : (prior.isEmpty ? "new" : "replay")))
      var pending = ""
      var byteCount = 0
      var toolCount = 0
      var hasContent = false
      var state = "completed"
      var detail = ""
      var nextNative: String?
      var lastFlush = ProcessInfo.processInfo.systemUptime
      func flush() throws {
        guard !pending.isEmpty else { return }
        try rows("UPDATE turns SET answer=answer||? WHERE id=?", [pending, run])
        emit(RunEvent("textDelta", run, pending))
        pending = ""
        lastFlush = ProcessInfo.processInfo.systemUptime
      }
      do {
        let call = AgentCall(
          c: current, directory: cwd, prompt: prompt, writeAccess: allowWrite, resume: resume,
          cancellation: cancellation, deadline: ProcessInfo.processInfo.systemUptime + timeout,
          tick: { if ProcessInfo.processInfo.systemUptime - lastFlush >= 0.06 { try flush() } }
        ) { update in
          switch update {
          case .text(let text):
            byteCount += text.utf8.count
            guard byteCount <= 2_000_000 else { throw LoomError("Answer exceeded output budget") }
            pending += text
            hasContent = hasContent || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if pending.utf8.count >= 2048 { try flush() }
          case .tool(let event, let label):
            try flush()
            toolCount += 1
            guard toolCount <= 4096 else { throw LoomError("Tool event budget exceeded") }
            let value = String(label.prefix(256))
            try self.rows("INSERT INTO events VALUES(?,?,?)", [run, event, value])
            emit(RunEvent(event, run, value))
          }
        }
        nextNative = try call.execute()
        guard hasContent else { throw LoomError("Agent returned an empty answer") }
      } catch Stop.cancelled {
        state = "cancelled"
        detail = "Stopped by user"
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
      try flush()
      try transaction {
        if state == "completed", c.kind == .research {
          let answer = try rows("SELECT answer FROM turns WHERE id=?", [run]).first?[0] ?? ""
          try captureReferences(run, answer: answer, conversation: c)
        }
        try rows("INSERT INTO events VALUES(?,?,?)", [run, "finished", state])
        try rows("UPDATE turns SET status=?,detail=? WHERE id=?", [state, detail, run])
        try rows(
          "UPDATE conversations SET native=? WHERE id=?",
          [state == "completed" ? nextNative.map { mode + $0 } : nil, id])
      }
      emit(RunEvent("finished", run, state))
      guard let result = try history(id).last else { throw LoomError("Run missing from history") }
      return result
    }
  }
}
