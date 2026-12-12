import Foundation

/// OpenCode 2.x reads invocation-specific configuration in a private server.
enum OpenCode {
  static let profile = "loom-local"
  typealias Rule = [String: String]
  private static func rules(access: AccessMode, approval: Bool) -> [Rule] {
    let allow =
      ["read", "glob", "grep"] + (access.writable ? ["edit"] : [])
      + (access == .full ? ["shell", "webfetch", "websearch"] : [])
    let asks = approval && access != .full
    var rules: [Rule] = [["action": "*", "resource": "*", "effect": "deny"]]
    rules += allow.map {
      ["action": $0, "resource": "*", "effect": $0 == "edit" && asks ? "ask" : "allow"]
    }
    rules += ["*.env", "*.env.*"].map { ["action": "read", "resource": $0, "effect": "deny"] }
    return rules
  }
  static func environment(access: AccessMode, approval: Bool = false) throws -> [String: String] {
    let config: JSON = [
      "agents": [
        profile: [
          "description": "Loom local session", "mode": "primary",
          "permissions": rules(access: access, approval: approval),
        ]
      ],
      "policies": ["plugin.use", "mcp.use"].map {
        ["action": $0, "resource": "*", "effect": "deny"]
      },
    ]
    let data = try JSONSerialization.data(withJSONObject: config)
    return ["OPENCODE_CONFIG_CONTENT": String(decoding: data, as: UTF8.self)]
  }
  static func verify(
    executable: URL, cwd: URL, snapshot: LaunchEnvironment, access: AccessMode,
    approval: Bool = false,
    check: () throws -> Void
  ) throws {
    let pipe = try Transport(
      agent: .opencode, executable: executable, arguments: ["debug", "agents", "--standalone"],
      cwd: cwd,
      snapshot: snapshot, environment: environment(access: access, approval: approval))
    defer { pipe.close() }
    let data = try pipe.collectOutput(check: check)
    let required = rules(access: access, approval: approval)
    guard let agents = try? JSONSerialization.jsonObject(with: data) as? [JSON] else {
      throw LoomError("OpenCode 权限清单不是完整 JSON（\(data.count) 字节）。")
    }
    guard
      let entry = agents.first(where: { $0["id"] as? String == profile }),
      let effective = entry["permissions"] as? [Rule]
    else { throw LoomError("OpenCode 未加载 Loom 的独立权限配置。") }
    guard
      let reset = effective.lastIndex(of: required[0]),
      effective[reset...].starts(with: required),
      effective.dropFirst(reset + required.count).allSatisfy({ $0["effect"] == "deny" })
    else {
      throw LoomError("OpenCode 未确认本回合的工具权限。请选择支持独立服务及 permissions 配置的 OpenCode 2.x。")
    }
  }
}

extension AgentCall {
  func openCode() throws -> String {
    func check() throws {
      if cancellation.isCancelled { throw Stop.cancelled }
      if ProcessInfo.processInfo.systemUptime >= deadline { throw Stop.timeout }
    }
    try OpenCode.verify(
      executable: executable, cwd: directory, snapshot: snapshot, access: access,
      check: check)
    var args = Agent.opencode.arguments(access: access)
    if let model = c.model { args += ["--model", model] }
    if let resume { args += ["--session", resume] }
    try check()
    let pipe = try Transport(
      agent: .opencode, executable: executable, arguments: args, cwd: directory,
      snapshot: snapshot, environment: OpenCode.environment(access: access))
    defer { pipe.close() }
    try pipe.writePrompt(prompt)
    var session: String?
    var finished = false
    var hasText = false
    while true {
      try check()
      try tick()
      let event: JSON
      do {
        guard let frame = try pipe.next() else { continue }
        event = frame
      } catch Stop.disconnected {
        try pipe.requireSuccess(check: check)
        guard finished, let session else { throw Stop.disconnected }
        return session
      }
      if let id = event["sessionID"] as? String, !id.isEmpty { session = id }
      let part = event["part"] as? JSON ?? [:]
      switch event["type"] as? String {
      case "text":
        if let text = part["text"] as? String, !text.isEmpty {
          try publish(.text(hasText ? "\n\n" + text : text))
          hasText = true
        }
      case "tool_use":
        let label = [
          part["tool"] as? String ?? "tool",
          (part["callID"] ?? part["callId"] ?? part["id"]) as? String,
        ].compactMap { $0 }.joined(separator: " · ")
        try publish(.tool("toolFinished", label))
      case "step_start": finished = false
      case "step_finish": finished = true
      case "error":
        let error = event["error"] as? JSON ?? [:]
        if let type = error["type"] as? String,
          ["provider.invalid-request", "provider.no-route"].contains(type)
        {
          throw LoomError("\(Diagnostic.model) · OpenCode 拒绝了请求，请检查当前账号可用的 provider/model。")
        }
        throw LoomError(
          "OpenCode: " + safeDiagnostic(error["message"] as? String ?? "")
            + ". 请检查 OpenCode 的模型与登录配置。")
      default: break
      }
    }
  }
}

extension LocalAgentSettings {
  public func openCodeModels() throws -> [String] {
    guard agent == .opencode else { throw LoomError("Model listing requires OpenCode") }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let pipe = try Transport(
      agent: agent, executable: executable(), arguments: ["models", "--standalone"], cwd: directory,
      snapshot: environment, environment: OpenCode.environment(access: .read))
    defer { pipe.close() }
    let deadline = ProcessInfo.processInfo.systemUptime + 15
    let data = try pipe.collectOutput {
      if ProcessInfo.processInfo.systemUptime >= deadline {
        throw LoomError("OpenCode model listing timed out")
      }
    }
    return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
      .filter { $0.contains("/") && !$0.contains(where: \.isWhitespace) && $0.count <= 160 }
  }

  /// Models reported by `codex app-server` (`model/list`), without hidden entries.
  public func codexModels() throws -> [String] {
    guard agent == .codex else { throw LoomError("Model listing requires Codex") }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let pipe = try Transport(
      agent: agent, executable: executable(), arguments: Agent.codex.arguments(access: .read),
      cwd: directory, snapshot: environment)
    defer { pipe.close() }
    let deadline = ProcessInfo.processInfo.systemUptime + 15
    func request(_ id: Int, _ method: String, _ params: JSON) throws -> JSON {
      try pipe.send(["id": id, "method": method, "params": params])
      while true {
        if ProcessInfo.processInfo.systemUptime >= deadline {
          throw LoomError("Codex model listing timed out")
        }
        guard let obj = try pipe.next(), obj["method"] == nil, obj["id"] as? Int == id else {
          continue
        }
        guard let result = obj["result"] as? JSON else {
          throw LoomError("\(method): " + safeDiagnostic(String(describing: obj["error"])))
        }
        return result
      }
    }
    _ = try request(1, "initialize", ["clientInfo": ["name": "loom", "version": "1"]])
    try pipe.send(["method": "initialized"])
    var models = [String]()
    var cursor: String?
    for page in 0..<5 {
      var params: JSON = [:]
      if let cursor { params["cursor"] = cursor }
      let result = try request(2 + page, "model/list", params)
      for item in result["data"] as? [JSON] ?? [] where item["hidden"] as? Bool != true {
        if let id = (item["model"] ?? item["id"]) as? String, id.utf8.count <= 160,
          !models.contains(id)
        {
          models.append(id)
        }
      }
      cursor = result["nextCursor"] as? String
      if cursor == nil { break }
    }
    return models
  }
}
