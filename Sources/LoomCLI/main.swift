import Darwin
import Foundation
import LoomCore

let help = """
  Loom · native local agents
    loom project add PATH | project list
    loom agent doctor [codex|claude]
    loom chat new --project ID [--agent codex|claude] [--model NAME]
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
      if ["--json", "--stdin", "--allow-write"].contains(key) {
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
func main() throws -> Int32 {
  let raw = Array(CommandLine.arguments.dropFirst())
  if raw.isEmpty || raw.contains("--help") || raw == ["-h"] {
    writeLine(help)
    return 0
  }
  let a = try Args(raw)
  let w = a.words
  let machine = a.flags.contains("--json")
  guard w.count >= 2 else { throw Usage(help) }
  if w[0] == "agent" && w[1] == "doctor" {
    let agents = w.count == 3 ? Agent.allCases.filter { $0.rawValue == w[2] } : Agent.allCases
    guard !agents.isEmpty else { throw Usage("Unknown agent") }
    var failed = false
    for agent in agents {
      do {
        let path = try agent.diagnose()
        writeLine(
          machine
            ? try json(["agent": agent.rawValue, "executable": path, "protocol": "ready"])
            : "\(agent.rawValue)  ready  \(path)")
      } catch {
        failed = true
        writeLine(
          machine
            ? try json(["agent": agent.rawValue, "error": error.localizedDescription])
            : "\(agent.rawValue)  \(error.localizedDescription)")
      }
    }
    return failed ? 1 : 0
  }
  let db = try Store()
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
  var retryOf: String?
  var question: String
  if w == [kind.rawValue, "new"] {
    guard let agent = Agent(rawValue: a.options["--agent"] ?? "codex") else {
      throw Usage("Unknown agent")
    }
    question = kind == .research ? try a.question() : ""
    c = try db.create(
      kind, project: a.options["--project"], agent: agent, model: a.options["--model"])
    if kind == .chat {
      writeLine(machine ? try json(c) : c.id)
      return 0
    }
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
  let turn = try db.send(
    c.id, question: question, request: a.options["--request-id"] ?? UUID().uuidString,
    allowWrite: a.flags.contains("--allow-write"), cancellation: stop, timeout: Double(seconds),
    retryOf: retryOf
  ) { event in
    if machine {
      if let line = try? json(event) { writeLine(line) }
    } else if event.type == "textDelta" {
      FileHandle.standardOutput.write(Data(event.value.utf8))
    } else {
      writeLine("[\(event.type)] \(event.value)", to: .standardError)
    }
  }
  if !machine {
    writeLine("")
    if !turn.detail.isEmpty { writeLine(turn.detail, to: .standardError) }
  }
  return ["completed": 0, "cancelled": 130, "timedOut": 124][turn.status] ?? 1
}
superviseIfRequested()
do { exit(try main()) } catch let error as Usage {
  writeLine(error.message, to: .standardError)
  exit(2)
} catch {
  writeLine(error.localizedDescription, to: .standardError)
  exit(1)
}
