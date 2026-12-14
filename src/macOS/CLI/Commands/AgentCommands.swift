import Darwin
import Foundation
import LoomCore

// `loom agent list` and `loom agent doctor`: installed agents and live connection checks.

extension CLI {
  /// Lists local agents or checks that each one can start.
  func agentCommand() async throws -> Int32? {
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
    return nil
  }
}
