import Darwin
import Foundation
import LoomCore

// Daemon state: `status`, `runtime info`, `permit list|allow|deny`, `run watch|stop`.

extension CLI {
  /// What needs attention, loomd info, pending approvals and run control.
  func runtimeCommand() async throws -> Int32? {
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
      var info = try db.info()
      info["client"] = LoomVersion.current.description
      writeLine(try json(info))
      return 0
    }
    if w == ["runtime", "restart"] {
      let waiting = try db.restartWhenIdle(closeTerminals: a.flags.contains("--close-terminals"))
      if machine {
        writeLine(try json(waiting))
      } else {
        let counts = ["turns", "queued", "approvals", "terminals", "checks"].map { "\($0) \(waiting[$0] ?? 0)" }
        writeLine("loomd will exit when idle (" + counts.joined(separator: ", ") + ")")
      }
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
      let remember = a.flags.contains("--for-chat")
      guard !remember || w[1] == "allow" else { throw Usage("--for-chat only applies to permit allow") }
      let answer = try db.answer(w[2], allow: w[1] == "allow", remember: remember, request: mutationID)
      writeLine(machine ? try json(answer) : answer.rawValue)
      return [.accepted, .alreadyAnswered].contains(answer) ? 0 : 1
    }
    if w.count >= 3, w[0] == "run", w[1] == "steer" {
      // `loom run steer RUN TEXT…` or `--question`/`--stdin`: join the running turn.
      let text = w.count > 3 ? w.dropFirst(3).joined(separator: " ") : try a.question()
      try db.steer(w[2], text: text)
      writeLine(machine ? try json(["steered": w[2]]) : "Sent to the running turn")
      return 0
    }
    if w.count == 3, w[0] == "run" {
      if w[1] == "stop" {
        try db.stop(w[2], request: mutationID)
        return 0
      }
      guard w[1] == "watch", let seq = Int(a.options["--after-seq"] ?? "0"), seq >= 0 else {
        throw Usage(help)
      }
      var lines = RunEventLines()
      try db.follow(w[2], afterSeq: seq, details: true) { entry in
        var event = entry.event
        event.tool = entry.tool
        if machine {
          if let line = try? json(entry) { writeLine(line) }
        } else if event.tool == nil {
          writeLine("\(entry.seq)  \(event.type)  \(event.value)")
        } else if let line = lines.line(event) {
          writeLine("\(entry.seq)  \(line)")
        }
      }
      return 0
    }
    return nil
  }
}
