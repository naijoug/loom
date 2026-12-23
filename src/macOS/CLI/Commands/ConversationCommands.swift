import Darwin
import Foundation
import LoomCore

// `loom chat|research list|new|send|ask|retry`: starts or continues a conversation turn in
// loomd and streams it to the terminal. Ctrl-C cancels; the exit code reflects the turn status.

/// `--access ask|auto|full` picks who decides approvals; `--allow-write` is the older spelling of ask.
func accessMode(_ a: Args, default fallback: AccessMode = .read) throws -> AccessMode {
  guard let raw = a.options["--access"] else { return a.flags.contains("--allow-write") ? .ask : fallback }
  guard let mode = AccessMode(rawValue: raw), AccessMode.chat.contains(mode) else {
    throw Usage("--access must be ask, auto or full")
  }
  guard !a.flags.contains("--allow-write") || mode == .ask else {
    throw Usage("Choose --access or --allow-write")
  }
  return mode
}
/// A foreground TTY owns its own approvals. Piped input, JSON mode and detached
/// processes never steal input from the caller or wait for an invisible prompt.
private func terminalBroker(machine: Bool, writable: Bool) -> PermissionBroker? {
  guard writable, !machine, isatty(STDIN_FILENO) == 1, isatty(STDERR_FILENO) == 1,
    tcgetpgrp(STDIN_FILENO) == getpgrp()
  else { return nil }
  let queue = DispatchQueue(label: "loom.cli.approvals")
  let broker = PermissionBroker()
  broker.onPresent { [weak broker] request in
    queue.async { [weak broker] in
      guard broker?.pending.contains(request) == true else { return }
      let fd = open("/dev/tty", O_RDONLY | O_NONBLOCK | O_CLOEXEC)
      guard fd >= 0 else {
        broker?.answer(request, allow: false)
        return
      }
      defer { close(fd) }
      _ = tcflush(fd, TCIFLUSH)
      writeLine(
        "\(request.agent.name) requests \(request.tool) for this turn:\n\(request.detail)\nAllow once? [y/N]",
        to: .standardError)
      while broker?.pending.contains(request) == true {
        guard tcgetpgrp(fd) == getpgrp() else { break }
        var bytes = [UInt8](repeating: 0, count: 256)
        let count = read(fd, &bytes, bytes.count)
        if count < 0 && (errno == EAGAIN || errno == EINTR) {
          Thread.sleep(forTimeInterval: 0.05)
          continue
        }
        let line =
          count > 0
          ? String(decoding: bytes.prefix(count), as: UTF8.self).trimmingCharacters(
            in: .whitespacesAndNewlines
          ).lowercased() : ""
        broker?.answer(request, allow: ["y", "yes"].contains(line))
        return
      }
      broker?.answer(request, allow: false)
    }
  }
  return broker
}

extension CLI {
  func newConversationAgent(for kind: Kind) throws -> Agent {
    if let name = a.options["--agent"] {
      guard let agent = Agent(rawValue: name == "claude-code" ? "claude" : name) else {
        throw Usage("Unknown agent")
      }
      return agent
    }
    guard let first = try db.localAgents().first(where: {
      $0.available && (kind == .chat || !$0.agent.isCustomACP)
    }) else {
      throw LoomError("No local agent is available. Open Agent Settings in Loom.")
    }
    return first.agent
  }

  /// Runs one Chat or Research turn in the foreground.
  func conversationCommand() async throws -> Int32 {
    guard let kind = Kind(rawValue: w[0]) else { throw Usage("Unknown command") }
    if w == [kind.rawValue, "list"] {
      let list = try db.conversations(kind)
      // JSON keeps the conversation shape scripts rely on; `loom status --json` has the states.
      let states =
        machine ? [:] : Dictionary(uniqueKeysWithValues: try db.statuses(kind).map { ($0.id, $0.attention) })
      writeLine(
        machine
          ? try json(list)
          : list.map { "\($0.id)  \((states[$0.id] ?? .idle).rawValue)  \($0.title)" }.joined(
            separator: "\n"))
      return 0
    }
    if kind == .research && (a.flags.contains("--allow-write") || a.options["--access"] != nil) {
      throw Usage("Research requires read-only access")
    }
    let seconds = try a.timeLimit()
    let c: Conversation
    let request = mutationID
    var retryOf: String?
    var question: String
    if w == [kind.rawValue, "new"] {
      let agent = try newConversationAgent(for: kind)
      question = kind == .research ? try a.researchQuestion() : ""
      if kind == .chat {
        c = try db.create(
          kind, project: projectOption(), agent: agent, model: a.options["--model"],
          request: request)
        writeLine(machine ? try json(c) : c.id)
        return 0
      }
      c = try db.researchForRequest(
        request, question: question, project: projectOption(), agent: agent,
        model: a.options["--model"])
      writeLine(
        machine ? try json(["type": "researchCreated", "id": c.id]) : c.id,
        to: machine ? .standardOutput : .standardError)
    } else {
      guard w.count == 3 else { throw Usage(help) }
      c = try db.conversation(w[2])
      guard c.kind == kind else { throw Usage("Conversation belongs to \(c.kind.rawValue)") }
      if w[1] == "logs" {
        let history = try db.history(c.id)
        for t in history {
          var lines = RunEventLines()
          for event in try db.diagnostics(t.id) {
            if machine { writeLine(try json(event)); continue }
            if let line = lines.line(event) { writeLine("\(event.runID)  \(line)") }
          }
          if !t.detail.isEmpty {
            writeLine(machine ? try json(RunEvent("diagnostic", t.id, t.detail)) : t.detail)
          }
        }
        return 0
      }
      if kind == .chat && w[1] == "revert" { return try revertTurn(c) }
      if kind == .chat && w[1] == "changes" {
        let turns = try db.history(c.id).filter {
          $0.changes != nil && (a.options["--turn"] == nil || a.options["--turn"] == $0.id)
        }
        if a.options["--turn"] != nil && turns.isEmpty { throw LoomError("No changes recorded for that turn") }
        for t in turns {
          let changes = try db.changes(t.id, path: a.options["--path"])
          if machine {
            writeLine(try json(changes))
            continue
          }
          writeLine("\(t.id)\(changes.overlap ? "  (another turn ran in this project meanwhile)" : "")")
          for file in changes.files {
            writeLine("  " + describe(file))
          }
          if let patch = changes.patch { writeLine(patch) }
          if changes.tooLarge { writeLine("  diff too large to show") }
        }
        return 0
      }
      if kind == .research && ["source", "sources"].contains(w[1]) {
        for t in try db.history(c.id) where a.options["--turn"] == nil || a.options["--turn"] == t.id
        {
          let refs = try db.citations(t.id)
          for (offset, ref) in refs.enumerated() {
            if w[1] == "sources" {
              let row = [
                "turn": t.id, "index": String(offset + 1), "reference": ref.id,
                "verified": String(ref.verified),
              ]
              writeLine(
                machine
                  ? try json(row)
                  : "\(t.id)  \(offset+1)  \(ref.id)  \(ref.verified ? "verified":"unverified")")
            } else if a.options["--turn"] == t.id && a.options["--index"] == String(offset + 1) {
              let source = try db.source(t.id, citation: ref)
              writeLine(
                machine
                  ? try json(["text": source.text, "changed": String(source.changed)]) : source.text)
              if source.changed { writeLine("Source changed since the report", to: .standardError) }
              return 0
            }
          }
        }
        guard w[1] == "sources" else { throw Usage("Choose a turn and index from research sources") }
        return 0
      }
      if w[1] == "show" {
        let history = try db.history(c.id)
        writeLine(
          machine
            ? try json(history)
            : history.map { t in
              let kind = t.errorKind.map { " (\($0.rawValue))" } ?? ""
              let usage = t.metrics.map(\.summary).flatMap { $0.isEmpty ? nil : "\n" + $0 } ?? ""
              return "\(t.question)\n\(t.answer)\n[\(t.status)]\(kind) \(t.detail)\(usage)"
            }.joined(separator: "\n\n"))
        return 0
      }
      if kind == .research && w[1] == "retry" {
        let turns = try db.history(c.id)
        let original: Turn?
        if let index = turns.firstIndex(where: { $0.request == request }), index > 0 {
          original = turns[index - 1]
        } else {
          original = turns.last
        }
        guard let original, !["running", "completed"].contains(original.status) else {
          throw Usage("No question to retry")
        }
        retryOf = original.id
        question = original.question
      } else {
        guard w[1] == (kind == .chat ? "send" : "ask") else { throw Usage("Unknown action") }
        question = try kind == .research ? a.researchQuestion() : a.question()
      }
    }
    return try streamTurn(
      c, question: question, request: request, seconds: seconds, access: accessMode(a), retryOf: retryOf)
  }

  /// Run one turn in the foreground: Ctrl-C stops it, approvals are asked in the terminal, the
  /// answer streams to stdout and events go to stderr (or JSON lines with --json).
  func streamTurn(
    _ c: Conversation, question: String, request: String, seconds: Int?, access: AccessMode,
    retryOf: String?
  ) throws -> Int32 {
    let stop = Cancellation()
    signal(SIGINT, SIG_IGN)
    let signalSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
    signalSource.setEventHandler { stop.cancel() }
    signalSource.resume()
    defer { signalSource.cancel() }
    var reused = false
    var lines = RunEventLines()
    var midLine = false
    let turn = try db.send(
      c.id, question: question, request: request,
      access: access, cancellation: stop, timeout: seconds,
      approvals: terminalBroker(machine: machine, writable: access.writable),
      waitForApproval: a.flags.contains("--wait-for-approval"), retryOf: retryOf
    ) { event in
      if event.type == "existing" { reused = true }
      if machine {
        if let line = try? json(event) { writeLine(line) }
      } else if ["textDelta", "snapshot"].contains(event.type) {
        FileHandle.standardOutput.write(Data(event.value.utf8))
        if !event.value.isEmpty { midLine = !event.value.hasSuffix("\n") }
      } else if let line = lines.line(event) {
        // The answer and these lines share the terminal; never continue its sentence.
        writeLine((midLine ? "\n" : "") + line, to: .standardError)
        midLine = false
      }
    }
    if !machine {
      writeLine(reused ? turn.answer : "")
      if !turn.detail.isEmpty { writeLine(turn.detail, to: .standardError) }
    }
    return ["completed": 0, "interrupted": 3, "cancelled": 130, "timedOut": 124][turn.status] ?? 1
  }
}
