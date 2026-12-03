import Darwin
import Foundation
import LoomCore

let help = """
  Loom · native local agents
    loom project add PATH | project list
    loom agent list | agent doctor [codex|claude|opencode] [--test-model]
    --terminal-env uses explicitly exported terminal provider settings for this command.
    loom chat new --project ID [--agent codex|claude|opencode] [--model NAME]
    loom chat send ID --stdin|--question TEXT [--allow-write] [--request-id ID]
    loom research new [--project ID] --question TEXT [--agent NAME] [--model NAME]
    loom research ask ID --question TEXT | research retry ID
    loom chat|research list | show ID | logs ID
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
      if ["--json", "--stdin", "--allow-write", "--terminal-env", "--test-model"].contains(key) {
        flags.insert(key)
      } else if [
        "--project", "--agent", "--model", "--question", "--request-id", "--turn", "--index",
        "--timeout-seconds",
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
  guard w.count >= 2 else { throw Usage(help) }
  let db = try Store()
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
      ]
      writeLine(
        machine
          ? try json(row)
          : "\(config.agent.name)  \(config.enabled ? "enabled":"disabled")  \(config.resolvedPath ?? "not found")"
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
      ? Agent.allCases.filter { $0.rawValue == (w[2] == "claude-code" ? "claude" : w[2]) }
      : try db.localAgents().filter(\.enabled).map(\.agent)
    guard !agents.isEmpty else { throw Usage("No matching enabled agent. Open Agent Settings.") }
    var failed = false
    for agent in agents {
      let config = try db.agentSettings(agent)
      var report = config.diagnostics()
      if a.flags.contains("--test-model"), report["protocol"] == "ready" {
        do {
          report["testedModel"] = try config.testModel()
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
    let p = try db.register(w[2])
    writeLine(machine ? try json(p) : p.id)
    return 0
  }
  guard let kind = Kind(rawValue: w[0]) else { throw Usage("Unknown command") }
  if w == [kind.rawValue, "list"] {
    let list = try db.conversations(kind)
    writeLine(
      machine ? try json(list) : list.map { "\($0.id)  \($0.title)" }.joined(separator: "\n"))
    return 0
  }
  if kind == .research && a.flags.contains("--allow-write") {
    throw Usage("Research requires read-only access")
  }
  let rawTimeout = a.options["--timeout-seconds"] ?? "300"
  guard let seconds = Int(rawTimeout), (1...1200).contains(seconds) else {
    throw Usage("Timeout must be 1–1200 seconds")
  }
  let c: Conversation
  let request = a.options["--request-id"] ?? UUID().uuidString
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
      guard let first = try db.localAgents().first(where: \.available) else {
        throw LoomError("No local agent is available. Open Agent Settings in Loom.")
      }
      agent = first.agent
    }
    question = kind == .research ? try a.question() : ""
    if kind == .chat {
      c = try db.create(
        kind, project: a.options["--project"], agent: agent, model: a.options["--model"])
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
          : history.map { "\($0.question)\n\($0.answer)\n[\($0.status)] \($0.detail)" }.joined(
            separator: "\n\n"))
      return 0
    }
    if kind == .research && w[1] == "retry" {
      guard let last = try db.history(c.id).last, !["running", "completed"].contains(last.status)
      else { throw Usage("No question to retry") }
      retryOf = last.id
      question = last.question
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
  let turn = try db.send(
    c.id, question: question, request: request,
    allowWrite: a.flags.contains("--allow-write"), cancellation: stop, timeout: Double(seconds),
    approvals: terminalBroker(machine: machine, writable: a.flags.contains("--allow-write")),
    retryOf: retryOf
  ) { event in
    if event.type == "existing" { reused = true }
    if machine {
      if let line = try? json(event) { writeLine(line) }
    } else if event.type == "textDelta" {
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
