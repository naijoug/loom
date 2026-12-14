import Darwin
import Foundation
import LoomCore

// `loom terminal list|new|stop` and `loom hook status|install|uninstall claude`.

extension CLI {
  /// Native terminal sessions hosted by loomd, and Claude Code terminal hooks.
  func terminalCommand() async throws -> Int32? {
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
    return nil
  }
}
