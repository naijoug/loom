import Foundation

// Registered ACP agents and the OpenCode backend choice: persistence in Store, discovery of
// installed ACP presets, and the matching DaemonClient calls.

extension Store {
  func registeredAgents() throws -> [Agent] {
    // The Loom Agent leads: it is the default when a provider is configured.
    try [.loom] + Agent.builtIns
      + rows("SELECT id FROM acp_agents ORDER BY id").compactMap {
        $0[0].flatMap(Agent.init(rawValue:))
      }
  }
  func openCodeBackend() throws -> String {
    let value =
      try rows("SELECT backend FROM agent_backends WHERE agent='opencode'").first?[0] ?? "acp"
    guard ["acp", "run"].contains(value) else { throw LoomError("无法识别已保存的 OpenCode 协议设置。") }
    return value
  }
  func acpLauncher(_ agent: Agent) throws -> ACPLauncher? {
    if agent == .opencode { return try openCodeBackend() == "acp" ? .openCode : nil }
    guard agent.isCustomACP else { return nil }
    guard
      let row = try rows(
        "SELECT launcher,arguments,capabilities FROM acp_agents WHERE id=?", [agent.rawValue]
      ).first,
      let command = row[0], let argv = row[1], let caps = row[2]
    else { throw LoomError("Unknown ACP registration") }
    return try ACPLauncher(
      command: command, arguments: JSONDecoder().decode([String].self, from: Data(argv.utf8)),
      capabilities: JSONDecoder().decode([String: String].self, from: Data(caps.utf8)))
  }
  func registerACP(key: String, command: String, arguments: [String], env: LaunchEnvironment) throws
    -> Agent
  {
    guard let agent = Agent(rawValue: "acp." + key), command.utf8.count <= 4096,
      !command.contains("\0"),
      command.hasPrefix("/")
        || command.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9._+-]*\z"#, options: .regularExpression)
          != nil,
      arguments.count <= 32, arguments.allSatisfy({ !$0.contains("\0") && $0.utf8.count <= 2048 })
    else { throw LoomError("Invalid ACP launcher or ID") }
    let argv = String(decoding: try JSONEncoder().encode(arguments), as: UTF8.self)
    if let prior = try rows(
      "SELECT launcher,arguments FROM acp_agents WHERE id=?", [agent.rawValue]
    ).first,
      prior != [command, argv]
    {
      throw LoomError("该 ID 已绑定其他启动器，请使用新的 ID。")
    }
    guard let path = agent.locate(path: nil, environment: env, command: command) else {
      throw LoomError("未检测到 ACP 程序 " + command)
    }
    let caps = try ACPLauncher(command: command, arguments: arguments, capabilities: [:]).probe(
      agent: agent, executable: URL(fileURLWithPath: path), snapshot: env)
    let json = String(decoding: try JSONEncoder().encode(caps), as: UTF8.self)
    try transaction {
      try rows(
        "INSERT INTO acp_agents VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET capabilities=excluded.capabilities WHERE launcher=excluded.launcher AND arguments=excluded.arguments",
        [agent.rawValue, command, argv, json])
      guard try rows("SELECT changes()").first?[0] == "1" else {
        throw LoomError("Conflicting ACP registration")
      }
    }
    return agent
  }
}

public struct ACPCandidate: Identifiable, Codable, Sendable {
  public let id, command: String
  public let arguments: [String]
}
extension DaemonClient {
  public func discoverACP() throws -> [ACPCandidate] {
    let rows: [Fields] = try rpc("acp.discover", env: environment)
    return try rows.map { p in
      try ACPCandidate(
        id: p.field("key"), command: p.field("command"),
        arguments: JSONDecoder().decode([String].self, from: Data(p.field("arguments").utf8)))
    }
  }
  public func registerACP(key: String, command: String, arguments: [String]) throws -> String {
    try rpc(
      "acp.register",
      [
        "key": key, "command": command,
        "arguments": String(decoding: try JSONEncoder().encode(arguments), as: UTF8.self),
      ], env: environment)
  }
  public func openCodeBackend(_ backend: String) throws {
    let _: Bool = try rpc("acp.backend", ["backend": backend, "request": UUID().uuidString])
  }
}
