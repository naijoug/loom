import CryptoKit
import Foundation

/// Per-agent command-line arguments for each access mode, and a launch diagnosis used by
/// connection checks in Settings.

extension Agent {
  func arguments(access: AccessMode) -> [String] {
    let writeAccess = access.writable
    switch self {
    case .acp, .loom: return []
    case .opencode: return ["run", "--standalone", "--format", "json", "--agent", OpenCode.profile]
    case .codex:
      return [
        "app-server", "--listen", "stdio://", "--disable", "hooks", "--disable", "plugins",
        "--disable", "apps", "--disable", "multi_agent", "--disable", "multi_agent_v2",
      ]
    case .claude:
      let tools = writeAccess ? "Read,Glob,Grep,Edit,Write,Bash" : "Read,Glob,Grep"
      let mode =
        switch access {
        case .read: "dontAsk"
        case .ask: "manual"
        case .auto: "auto"
        case .full: "bypassPermissions"
        }
      // Claude Code refuses bypassPermissions in restricted mode; --tools still bounds the tool list.
      return [
        "-p", "--verbose", "--input-format", "stream-json", "--output-format", "stream-json",
        "--include-partial-messages",
      ] + (access == .full ? [] : ["--restricted"]) + [
        "--safe-mode", "--strict-mcp-config",
        "--tools", tools, "--allowedTools", "Read,Glob,Grep", "--permission-mode", mode,
        "--permission-prompts", writeAccess ? "host" : "none",
      ] + (writeAccess ? ["--permission-prompt-tool", "stdio"] : [])
    }
  }
  /// Verify executable discovery and the actual protocol handshake without sending a model prompt.
  public func diagnose(executable: URL) throws -> String {
    if self == .codex || self == .claude {
      return try diagnose(executable: executable, snapshot: .fast)
    }
    if let acp = try DaemonClient().agentSettings(self).acp {
      _ = try acp.probe(agent: self, executable: executable, snapshot: .fast)
      return executable.path
    }
    return try diagnose(executable: executable, snapshot: .fast)
  }
  func diagnose(executable: URL, snapshot: LaunchEnvironment) throws -> String {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    if self == .opencode {
      let deadline = ProcessInfo.processInfo.systemUptime + 12
      try OpenCode.verify(executable: executable, cwd: root, snapshot: snapshot, access: .read)
      {
        if ProcessInfo.processInfo.systemUptime > deadline {
          throw LoomError("OpenCode connection check timed out")
        }
      }
      return executable.path
    }
    let pipe = try Transport(
      agent: self, executable: executable, arguments: arguments(access: .read), cwd: root,
      snapshot: snapshot)
    defer { pipe.close() }
    let initMessage: JSON =
      self == .codex
      ? [
        "id": 1, "method": "initialize",
        "params": ["clientInfo": ["name": "loom", "version": "1"]],
      ]
      : ["type": "control_request", "request_id": "doctor", "request": ["subtype": "initialize"]]
    try pipe.send(initMessage)
    let until = ProcessInfo.processInfo.systemUptime + 10
    while ProcessInfo.processInfo.systemUptime < until {
      do {
        guard let obj = try pipe.next() else { continue }
        if self == .codex, obj["id"] as? Int == 1, obj["result"] is JSON {
          try pipe.send(["method": "initialized"])
          return executable.path
        }
        if self == .claude, let response = obj["response"] as? JSON,
          response["request_id"] as? String == "doctor",
          response["subtype"] as? String == "success"
        {
          return executable.path
        }
      } catch Stop.disconnected {
        throw LoomError("Agent closed the connection during initialization")
      }
    }
    throw LoomError("Agent handshake timed out")
  }
}
