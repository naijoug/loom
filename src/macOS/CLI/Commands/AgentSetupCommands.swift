import Darwin
import Foundation
import LoomCore

// Agent setup: `agent models`, `acp discover|register`, `agent backend opencode`.

extension CLI {
  /// Model lists, generic ACP agent discovery and registration, and the OpenCode backend.
  func agentSetupCommand() async throws -> Int32? {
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
    return nil
  }
}
