import Darwin
import Foundation
import LoomCore

let help = """
  Loom · native local agents
    loom acp discover | register ID [--command PROGRAM [--arguments JSON_ARRAY]]
    loom agent models AGENT
    loom agent backend opencode acp|run
    loom project add PATH | project list
    loom agent list | agent doctor [codex|claude|opencode] [--test-model]
    --terminal-env uses explicitly exported terminal provider settings for this command.
    loom chat new --project ID [--agent codex|claude|opencode] [--model NAME]
    loom chat send ID --stdin|--question TEXT [--access ask|auto|full | --allow-write] [--request-id ID]
    loom research new [--project ID] --question TEXT [--agent NAME] [--model NAME]
    loom research ask ID --question TEXT | research retry ID
    loom chat|research list | show ID | logs ID
    loom status   conversations waiting for approval, failed, running or unread
    loom run watch ID [--after-seq N] | run stop ID | runtime info
    loom terminal list | new [--agent NAME] [--project ID] [--login] | stop ID
    loom hook status | install claude | uninstall claude
    loom permit list | permit allow ID | permit deny ID
    --wait-for-approval allows another client to answer a writable turn.
    loom research sources ID | source ID --turn TURN --index N
    --timeout-seconds N sets the time limit (1–1200 seconds).
    Add --json for structured output. Ctrl-C stops a foreground run.
  """
struct Usage: Error {
  let message: String
  init(_ text: String) { message = text }
}
struct Args {
  var options = [String: String](), flags = Set<String>(), words = [String]()
  init(_ input: [String]) throws {
    var i = 0
    while i < input.count {
      let key = input[i]
      i += 1
      if [
        "--json", "--stdin", "--allow-write", "--terminal-env", "--test-model",
        "--wait-for-approval", "--login",
      ].contains(key) {
        flags.insert(key)
      } else if [
        "--command", "--arguments", "--project", "--agent", "--model", "--question", "--request-id",
        "--turn", "--index", "--access",
        "--timeout-seconds", "--after-seq",
      ].contains(key) {
        guard i < input.count else { throw Usage("Missing value for " + key) }
        options[key] = input[i]
        i += 1
      } else if key.hasPrefix("-") {
        throw Usage("Unknown option " + key)
      } else {
        words.append(key)
      }
    }
  }
  func question() throws -> String {
    if flags.contains("--stdin") {
      guard options["--question"] == nil else { throw Usage("Choose one input source") }
      var d = Data()
      while d.count <= 65536 {
        let part =
          try FileHandle.standardInput.read(upToCount: min(8192, 65537 - d.count)) ?? Data()
        if part.isEmpty { break }
        d.append(part)
      }
      guard d.count <= 65536, let text = String(data: d, encoding: .utf8) else {
        throw Usage("Invalid question")
      }
      return text
    }
    guard let text = options["--question"], !text.isEmpty else {
      throw Usage("Pass --question or --stdin")
    }
    return text
  }
}
func writeLine(_ value: String, to handle: FileHandle = .standardOutput) {
  handle.write(Data((value + "\n").utf8))
}
func json<T: Encodable>(_ value: T) throws -> String {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  return String(decoding: try encoder.encode(value), as: UTF8.self)
}
/// `--access ask|auto|full` picks who decides approvals; `--allow-write` is the older spelling of ask.
private func accessMode(_ a: Args) throws -> AccessMode {
  guard let raw = a.options["--access"] else { return a.flags.contains("--allow-write") ? .ask : .read }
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
func main() async throws -> Int32 {
  let raw = Array(CommandLine.arguments.dropFirst())
  if raw.isEmpty || raw.contains("--help") || raw == ["-h"] {
    writeLine(help)
    return 0
  }
  let a = try Args(raw)
  let w = a.words
  let machine = a.flags.contains("--json")
  guard w.count >= 2 || w == ["status"] else { throw Usage(help) }
  let db = try DaemonClient()
  let mutationID = a.options["--request-id"] ?? UUID().uuidString
  if w == ["terminal", "list"] {
    let list = try db.terminals()
    writeLine(
      machine
        ? try json(list)
        : list.map { "\($0.id)  \($0.agent)  " + ($0.exitCode.map { "exit \($0)" } ?? $0.status) }
          .joined(separator: "\n"))
    return 0
  }
  if w == ["terminal", "new"] {
    db.useEnvironment(
      await ShellEnvironment.shared.snapshot(terminal: a.flags.contains("--terminal-env")))
    let agent: Agent
    if let name = a.options["--agent"] {
      guard let chosen = Agent(rawValue: name == "claude-code" ? "claude" : name) else {
        throw Usage("Unknown agent")
      }
      agent = chosen
    } else {
      guard let first = try db.localAgents().first(where: { $0.available && !$0.agent.isCustomACP })
      else {
        throw Usage("No enabled local agent")
      }
      agent = first.agent
    }
    let t = try db.newTerminal(
      agent: agent, project: a.options["--project"], login: a.flags.contains("--login"),
      request: mutationID)
    writeLine(machine ? try json(t) : t.id)
    return 0
  }
  if w.count == 3, w.prefix(2) == ["terminal", "stop"] {
    try db.stopTerminal(w[2])
    return 0
  }
  if w == ["hook", "status"] || w == ["hook", "install", "claude"]
    || w == ["hook", "uninstall", "claude"]
  {
    if w[1] != "status" { try db.setTerminalHook(w[1] == "install") }
    let enabled = try db.terminalHookEnabled()
    writeLine(
      machine
        ? try json(["claude": enabled])
        : "Claude Code terminal hooks " + (enabled ? "enabled" : "disabled"))
    return 0
  }
  if w.count == 3, w.prefix(2) == ["agent", "models"] {
    guard let agent = Agent(rawValue: w[2]) else { throw Usage("Unknown agent") }
    db.useEnvironment(
      await ShellEnvironment.shared.snapshot(terminal: a.flags.contains("--terminal-env")))
    let models = try db.models(agent)
    writeLine(machine ? try json(models) : models.joined(separator: "\n"))
    return 0
  }
  if w == ["acp", "discover"] {
    db.useEnvironment(await ShellEnvironment.shared.snapshot())
    for c in try db.discoverACP() {
      writeLine(
        machine ? try json(c) : c.id + "  " + c.command + " " + c.arguments.joined(separator: " "))
    }
    return 0
  }
  if w.count == 3, w.prefix(2) == ["acp", "register"] {
    db.useEnvironment(await ShellEnvironment.shared.snapshot())
    let command: String
    let args: [String]
    if let program = a.options["--command"] {
      command = program
      guard
        let decoded = try? JSONDecoder().decode(
          [String].self, from: Data((a.options["--arguments"] ?? "[]").utf8))
      else {
        throw Usage("--arguments expects a JSON string array")
      }
      args = decoded
    } else {
      guard a.options["--arguments"] == nil,
        let preset = try db.discoverACP().first(where: { $0.id == w[2] })
      else {
        throw Usage("Choose an installed preset from acp discover, or pass --command PROGRAM")
      }
      command = preset.command
      args = preset.arguments
    }
    let id = try db.registerACP(key: w[2], command: command, arguments: args)
    writeLine(machine ? try json(["id": id]) : id)
    return 0
  }
  if w.count == 4, w.prefix(3) == ["agent", "backend", "opencode"] {
    try db.openCodeBackend(w[3])
    writeLine(machine ? try json(["backend": w[3]]) : w[3])
    return 0
  }
  if w == ["status"] {
    let waiting = try db.statuses().filter { $0.attention != .idle }
    if machine {
      writeLine(try json(waiting))
    } else {
      for s in waiting {
        let title = s.title.isEmpty ? "(untitled)" : s.title
        let extra = s.approvals > 1 ? " ×\(s.approvals)" : ""
        writeLine("\(s.id)  \(s.kind.rawValue)  \(s.attention.rawValue)\(extra)  \(title)")
      }
    }
    return 0
  }
  if w == ["runtime", "info"] {
    writeLine(try json(db.info()))
    return 0
  }
  if w == ["permit", "list"] {
    for r in try db.pending() {
      writeLine(
        machine ? try json(r) : "\(r.id.uuidString)  \(r.agent.name) · \(r.tool)\n\(r.detail)")
    }
    return 0
  }
  if w.count == 3, w[0] == "permit", ["allow", "deny"].contains(w[1]) {
    let answer = try db.answer(w[2], allow: w[1] == "allow", request: mutationID)
    writeLine(machine ? try json(answer) : answer.rawValue)
    return [.accepted, .alreadyAnswered].contains(answer) ? 0 : 1
  }
  if w.count == 3, w[0] == "run" {
    if w[1] == "stop" {
      try db.stop(w[2], request: mutationID)
      return 0
    }
    guard w[1] == "watch", let seq = Int(a.options["--after-seq"] ?? "0"), seq >= 0 else {
      throw Usage(help)
    }
    try db.follow(w[2], afterSeq: seq) { entry in
      if machine {
        if let line = try? json(entry) { writeLine(line) }
      } else {
        writeLine("\(entry.seq)  \(entry.event.type)  \(entry.event.value)")
      }
    }
    return 0
  }
  if ["agent", "chat", "research"].contains(w[0])
    && ["list", "new", "doctor", "send", "ask", "retry"].contains(w[1])
  {
    db.useEnvironment(
      await ShellEnvironment.shared.snapshot(terminal: a.flags.contains("--terminal-env")))
  }
  if w == ["agent", "list"] {
    for config in try db.localAgents() {
      let row = [
        "agent": config.agent.rawValue, "enabled": String(config.enabled),
        "executable": config.resolvedPath ?? "", "model": config.model ?? "",
        "transport": config.acp == nil ? (config.agent == .opencode ? "run" : "native") : "acp",
      ]
      writeLine(
        machine
          ? try json(row)
          : "\(config.agent.isCustomACP ? config.agent.rawValue : config.agent.name)  \(config.enabled ? "enabled":"disabled")  \(config.resolvedPath ?? "not found")"
      )
    }
    return 0
  }
  if w[0] == "agent" && w[1] == "doctor" {
    guard w.count == 2 || w.count == 3 else { throw Usage("Expected agent doctor [AGENT]") }
    if a.flags.contains("--test-model") && w.count != 3 {
      throw Usage("Choose one AGENT for --test-model")
    }
    let agents =
      w.count == 3
      ? try db.localAgents().map(\.agent).filter {
        $0.rawValue == (w[2] == "claude-code" ? "claude" : w[2])
      }
      : try db.localAgents().filter(\.enabled).map(\.agent)
    guard !agents.isEmpty else { throw Usage("No matching enabled agent. Open Agent Settings.") }
    var failed = false
    for agent in agents {
      let config = try db.agentSettings(agent)
      var report = try db.diagnose(agent)
      if a.flags.contains("--test-model"), report["protocol"] == "ready" {
        do {
          report["testedModel"] = try db.testModel(agent)
          report["modelAccess"] = "verified"
        } catch {
          report["modelAccess"] = "failed"
          report["error"] = error.localizedDescription
        }
      }
      failed = failed || report["error"] != nil
      if machine {
        writeLine(try json(report))
      } else {
        writeLine(
          [
            agent.name, report["executable"] ?? "unavailable", config.environmentSource,
            "protocol=" + (report["protocol"] ?? ""), "auth=" + (report["authentication"] ?? ""),
            "model=" + (report["modelAccess"] ?? ""),
            report["error"] ?? config.environmentWarning ?? "",
          ].joined(separator: "  "))
      }
    }
    return failed ? 1 : 0
  }
  if w == ["project", "list"] {
    let list = try db.projects()
    writeLine(
      machine ? try json(list) : list.map { "\($0.id)  \($0.path)" }.joined(separator: "\n"))
    return 0
  }
  if w.count == 3 && w.prefix(2) == ["project", "add"] {
    let p = try db.register(w[2], request: mutationID)
    writeLine(machine ? try json(p) : p.id)
    return 0
  }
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
  let rawTimeout = a.options["--timeout-seconds"] ?? "300"
  guard let seconds = Int(rawTimeout), (1...1200).contains(seconds) else {
    throw Usage("Timeout must be 1–1200 seconds")
  }
  let c: Conversation
  let request = mutationID
  var retryOf: String?
  var question: String
  if w == [kind.rawValue, "new"] {
    let agent: Agent
    if let name = a.options["--agent"] {
      guard let chosen = Agent(rawValue: name == "claude-code" ? "claude" : name) else {
        throw Usage("Unknown agent")
      }
      agent = chosen
    } else {
      guard
        let first = try db.localAgents().first(where: {
          $0.available && (kind == .chat || !$0.agent.isCustomACP)
        })
      else {
        throw LoomError("No local agent is available. Open Agent Settings in Loom.")
      }
      agent = first.agent
    }
    question = kind == .research ? try a.question() : ""
    if kind == .chat {
      c = try db.create(
        kind, project: a.options["--project"], agent: agent, model: a.options["--model"],
        request: request)
      writeLine(machine ? try json(c) : c.id)
      return 0
    }
    c = try db.researchForRequest(
      request, question: question, project: a.options["--project"], agent: agent,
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
        for event in try db.diagnostics(t.id) {
          writeLine(machine ? try json(event) : "\(event.runID)  \(event.type)  \(event.value)")
        }
        if !t.detail.isEmpty {
          writeLine(machine ? try json(RunEvent("diagnostic", t.id, t.detail)) : t.detail)
        }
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
      question = try a.question()
    }
  }
  let stop = Cancellation()
  signal(SIGINT, SIG_IGN)
  let signalSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
  signalSource.setEventHandler { stop.cancel() }
  signalSource.resume()
  defer { signalSource.cancel() }
  var reused = false
  let access = try accessMode(a)
  let turn = try db.send(
    c.id, question: question, request: request,
    access: access, cancellation: stop, timeout: Double(seconds),
    approvals: terminalBroker(machine: machine, writable: access.writable),
    waitForApproval: a.flags.contains("--wait-for-approval"), retryOf: retryOf
  ) { event in
    if event.type == "existing" { reused = true }
    if machine {
      if let line = try? json(event) { writeLine(line) }
    } else if ["textDelta", "snapshot"].contains(event.type) {
      FileHandle.standardOutput.write(Data(event.value.utf8))
    } else {
      writeLine("[\(event.type)] \(event.value)", to: .standardError)
    }
  }
  if !machine {
    writeLine(reused ? turn.answer : "")
    if !turn.detail.isEmpty { writeLine(turn.detail, to: .standardError) }
  }
  return ["completed": 0, "interrupted": 3, "cancelled": 130, "timedOut": 124][turn.status] ?? 1
}
superviseIfRequested()
do { exit(try await main()) } catch let error as Usage {
  writeLine(error.message, to: .standardError)
  exit(2)
} catch {
  writeLine(error.localizedDescription, to: .standardError)
  exit(1)
}
