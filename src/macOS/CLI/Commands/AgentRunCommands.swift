import Foundation
import LoomCore

// `loom agent run`: one task in the current directory, like `pi -p`. It goes through loomd like
// the App, so the same chat shows up in the desktop window. Also `loom skill …` and
// `loom prompt …` for the Loom Agent's skills and prompt templates.

extension CLI {
  func agentRunCommand() async throws -> Int32? {
    guard w.count >= 2, w[0] == "agent", w[1] == "run" else { return nil }
    let positional = w.dropFirst(2).joined(separator: " ")
    let question: String
    if positional.isEmpty {
      question = try a.question()
    } else {
      guard a.options["--question"] == nil, !a.flags.contains("--stdin") else {
        throw Usage("Give the task as words or with --question/--stdin, not both")
      }
      question = positional
    }
    let rawTimeout = a.options["--timeout-seconds"] ?? "600"
    guard let seconds = Int(rawTimeout), (1...1200).contains(seconds) else {
      throw Usage("Timeout must be 1–1200 seconds")
    }
    // Check options before anything is created.
    let access = try accessMode(a, default: .ask)
    let project: String
    if let id = a.options["--project"] {
      project = id
    } else {
      project = try db.register(FileManager.default.currentDirectoryPath).id
    }
    let agent = try a.options["--agent"].map { name -> Agent in
      guard let chosen = Agent(rawValue: name == "claude-code" ? "claude" : name) else {
        throw Usage("Unknown agent")
      }
      return chosen
    } ?? .loom
    // --continue picks up the newest chat this agent has in the project.
    var conversation: Conversation?
    if a.flags.contains("--continue") {
      conversation = try db.conversations(.chat).first { $0.project == project && $0.agent == agent }
      if conversation == nil { writeLine("No earlier chat here; starting a new one.", to: .standardError) }
    }
    let c = try conversation
      ?? db.create(.chat, project: project, agent: agent, model: a.options["--model"])
    if !machine { writeLine("[chat] \(c.id)", to: .standardError) }
    return try streamTurn(
      c, question: question, request: mutationID, seconds: seconds,
      access: access, retryOf: nil)
  }

  /// `loom skill list|new|add|remove` and `loom prompt list|new|add|remove`.
  func resourceCommand() throws -> Int32? {
    guard w.count >= 2, ["skill", "prompt"].contains(w[0]) else { return nil }
    let kind: AgentResource.Kind = w[0] == "skill" ? .skill : .prompt
    switch (w[1], w.count) {
    case ("list", 2):
      var project = a.options["--project"]
      if project == nil, let here = try? db.projects().first(where: {
        $0.path == URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
          .standardizedFileURL.resolvingSymlinksInPath().path
      }) {
        project = here.id
      }
      let items = try db.agentResources(kind, project: project)
      if machine { writeLine(try json(items)); return 0 }
      if items.isEmpty { writeLine("None found. Create one with: loom \(w[0]) new NAME") }
      for r in items {
        let flag = r.manualOnly ? " (only /skill:\(r.name))" : ""
        let call = kind == .skill ? "/skill:" + r.name : "/" + r.name + (r.argumentHint.map { " " + $0 } ?? "")
        writeLine("\(call)  [\(r.source)]\(flag)\n    \(r.description)\n    \(r.path)")
      }
      return 0
    case ("new", 3):
      let path = try db.createAgentResource(kind, name: w[2], description: a.options["--description"])
      writeLine(machine ? try json(["path": path]) : "Created \(path)")
      return 0
    case ("add", 3):
      let r = try db.importAgentResource(kind, from: w[2])
      writeLine(machine ? try json(r) : "Added \(r.name) → \(r.path)")
      return 0
    case ("remove", 3):
      try db.removeAgentResource(kind, name: w[2])
      writeLine(machine ? try json(["removed": w[2]]) : "Moved \(w[2]) to the Trash")
      return 0
    default:
      throw Usage(help)
    }
  }
}
