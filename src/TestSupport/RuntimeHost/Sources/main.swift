// Single host exercising the public Store entry point used by the desktop.
import Foundation
import LoomCore

superviseIfRequested()
func verify(_ condition: Bool, _ message: String) throws {
  if !condition { throw LoomError(message) }
}
func main() async throws {
  let args = CommandLine.arguments
  if args.count == 3, args[1] == "--crash-before-publish" {
    try runDaemon { event in
      if args[2] == event.type
        || (args[2] == "approved" && event.type == "approval"
          && event.value.hasSuffix("delivered · allow"))
      {
        _exit(76)
      }
    }
    return
  }
  guard args.count == 3, let agent = Agent(rawValue: args[1]) else {
    throw LoomError("RuntimeHost AGENT PROJECT")
  }
  let db = try Store()
  db.useEnvironment(await ShellEnvironment.shared.snapshot())
  let p = try db.register(args[2])
  let env = ProcessInfo.processInfo.environment
  let real = env["LOOM_P1_REAL"] == "1"
  let c = try db.create(
    .chat, project: p.id, agent: agent, model: real && agent == .codex ? "gpt-6.2-sol" : nil)
  let questions =
    real
    ? [
      "Read Config.swift; answer only with the sample limit.", "Increase the last number by one.",
      "Increase your last answer once more.",
    ] : ["one", "two", "three"]
  var pids = [Int32]()
  for (idx, q) in questions.enumerated() {
    let t = try db.send(c.id, question: q, timeout: 150)
    try verify(t.status == "completed", "turn \(idx): \(t.status) \(t.detail)")
    if real {
      try verify(t.answer.contains(String(37 + idx)), "Missing expected answer in turn \(idx)")
    }
    let event = try db.diagnostics(t.id).first { $0.type == "runtime" }?.value ?? ""
    try verify(
      event.hasPrefix(idx == 0 ? "opened" : "reused"), "Unexpected runtime event: " + event)
    guard let pid = Int32(event.components(separatedBy: "pid=").last ?? "") else {
      throw LoomError("Missing pid")
    }
    pids.append(pid)
  }
  try verify(Set(pids).count == 1, "Provider process changed")
  if !real {
    let t = try db.send(c.id, question: "write turn", allowWrite: true)
    let ev = try db.diagnostics(t.id).filter { $0.type == "runtime" }
    try verify(
      t.status == "completed" && ev.first?.value.hasPrefix("opened") == true,
      "Expected a new writable process")
    try verify(ev.first?.value != "opened pid=\(pids[0])", "Read-only process reused for editing")
    let other = try Store(root: db.root)
    other.useEnvironment(await ShellEnvironment.shared.snapshot())
    _ = try other.send(c.id, question: "another host", allowWrite: true)
    let next = try db.send(c.id, question: "back to first host", allowWrite: true)
    try verify(
      try db.diagnostics(next.id).contains { $0.type == "runtime" && $0.value.hasPrefix("opened") },
      "A different host advanced history but the stale process was reused")
  }
  print("\(agent.rawValue): three completed turns, one supervised process (\(pids[0]))")
}
do { try await main() } catch {
  FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
  exit(1)
}
