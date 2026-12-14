import Foundation

// Generic Agent Client Protocol (ACP) adapter: launcher description, a JSON-RPC peer over
// stdio, and `AgentCall.runACP`, which maps ACP session updates and permission requests
// onto Loom's `Update` stream and permission broker.

public struct ACPLauncher: Codable, Equatable, Sendable {
  public let command: String
  public let arguments: [String]
  public let capabilities: [String: String]

  static let openCode = ACPLauncher(command: "opencode", arguments: ["acp"], capabilities: [:])
  static let presets: [(String, String, [String])] = [
    ("copilot", "copilot", ["--acp", "--stdio"]), ("kimi", "kimi", ["acp"]),
    ("vibe", "vibe-acp", []),
    ("gemini", "gemini", ["--acp"]), ("codex-acp", "codex-acp", []),
    ("claude-acp", "claude-agent-acp", []),
  ]

  func start(
    agent: Agent, executable: URL, directory: URL, snapshot: LaunchEnvironment, access: AccessMode,
    check: () throws -> Void
  ) throws -> Transport {
    var extra = [String: String]()
    if agent == .opencode {
      try OpenCode.verify(
        executable: executable, cwd: directory, snapshot: snapshot,
        access: access, approval: true, check: check)
      extra = try OpenCode.environment(access: access, approval: true)
    }
    try check()
    return try Transport(
      agent: agent, executable: executable, arguments: arguments, cwd: directory,
      snapshot: snapshot, environment: extra)
  }

  func probe(agent: Agent, executable: URL, snapshot: LaunchEnvironment) throws -> [String: String]
  {
    try withPeer(agent: agent, executable: executable, snapshot: snapshot) { peer, _ in
      try peer.initialize()
    }
  }

  func models(agent: Agent, executable: URL, snapshot: LaunchEnvironment) throws -> [String] {
    try withPeer(agent: agent, executable: executable, snapshot: snapshot) { peer, cwd in
      let caps = try peer.initialize()
      let setup = try peer.request("session/new", ["cwd": cwd.path, "mcpServers": []])
      guard let id = setup["sessionId"] as? String, !id.isEmpty else {
        throw LoomError("Invalid ACP session")
      }
      let options = setup["configOptions"] as? [JSON] ?? []
      let ids: [String]
      if let choice = options.first(where: { $0["category"] as? String == "model" }) {
        ids = ACPPeer.offered(choice)
      } else {
        ids = ((setup["models"] as? JSON)?["availableModels"] as? [JSON] ?? []).compactMap {
          $0["modelId"] as? String
        }
      }
      if caps["closeSession"] == "true" { _ = try peer.request("session/close", ["sessionId": id]) }
      var seen = Set<String>()
      return ids.filter {
        !$0.isEmpty && $0.utf8.count <= 160 && !$0.hasPrefix("-")
          && $0.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil
          && seen.insert($0).inserted
      }
    }
  }

  private func withPeer<T>(
    agent: Agent, executable: URL, snapshot: LaunchEnvironment, body: (ACPPeer, URL) throws -> T
  ) throws -> T {
    let cwd = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: cwd, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: cwd) }
    let until = ProcessInfo.processInfo.systemUptime + 20
    func check() throws {
      if ProcessInfo.processInfo.systemUptime > until { throw LoomError("ACP 握手超时。") }
    }
    let pipe = try start(
      agent: agent, executable: executable, directory: cwd, snapshot: snapshot, access: .read,
      check: check)
    defer { pipe.close() }
    let peer = ACPPeer(pipe: pipe) {
      try check()
      return try pipe.next()
    }
    return try body(peer, cwd)
  }
}

private final class ACPPeer {
  let pipe: Transport
  let next: () throws -> JSON?
  var receive: ((String, JSON, Any?) throws -> Void)?
  init(pipe: Transport, next: @escaping () throws -> JSON?) {
    self.pipe = pipe
    self.next = next
  }

  func request(_ method: String, _ params: JSON) throws -> JSON {
    let id = UUID().uuidString
    try pipe.send(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
    while true {
      guard let frame = try next() else { continue }
      guard frame["jsonrpc"] as? String == "2.0" else { throw LoomError("Invalid ACP frame") }
      if let incoming = frame["method"] as? String {
        if let receive {
          try receive(incoming, frame["params"] as? JSON ?? [:], frame["id"])
        } else if let id = frame["id"] {
          try unsupported(id)
        }
        continue
      }
      guard frame["id"] as? String == id else { throw LoomError("Unexpected ACP response ID") }
      if let reason = pipe.interruptReason { throw reason }
      if let error = frame["error"] as? JSON {
        if error["code"] as? Int == -32800 { throw Stop.agentCancelled }
        throw ACPFailure(
          method: method, code: error["code"] as? Int ?? 0,
          category: safeDiagnostic(error["message"] as? String ?? ""),
          missingSession: Self.missingSession(error, params: params))
      }
      guard let result = frame["result"] as? JSON else {
        throw LoomError("Missing ACP result for " + method)
      }
      return result
    }
  }
  static func offered(_ option: JSON) -> [String] {
    (option["options"] as? [JSON] ?? []).flatMap { $0["options"] as? [JSON] ?? [$0] }.compactMap {
      $0["value"] as? String
    }
  }
  func configure(session sid: String, setup: JSON, model: String?, mode: String?) throws -> String?
  {
    var options = setup["configOptions"] as? [JSON] ?? []
    let modelOption = options.first { $0["category"] as? String == "model" }?["id"] as? String
    func select(_ category: String, _ value: String) throws {
      func selectionError(_ message: String) -> LoomError {
        LoomError(category == "model" ? "\(Diagnostic.model) · \(message)" : message)
      }
      if let option = options.first(where: { $0["category"] as? String == category }),
        let key = option["id"] as? String
      {
        guard Self.offered(option).contains(value) else {
          throw selectionError("ACP 未提供 \(category) 选项 \(value)。")
        }
        if option["currentValue"] as? String != value {
          let result = try request(
            "session/set_config_option", ["sessionId": sid, "configId": key, "value": value])
          options = result["configOptions"] as? [JSON] ?? []
          guard
            options.contains(where: {
              $0["id"] as? String == key && $0["currentValue"] as? String == value
            })
          else {
            throw selectionError("ACP 未确认 \(category) 选择。")
          }
        }
      } else if category == "model", let models = setup["models"] as? JSON,
        (models["availableModels"] as? [JSON])?.contains(where: {
          $0["modelId"] as? String == value
        }) == true
      {
        _ = try request("session/set_model", ["sessionId": sid, "modelId": value])
      } else {
        throw selectionError("ACP 未协商 \(category) 选择能力。")
      }
    }
    if let model { try select("model", model) }
    if let mode { try select("mode", mode) }
    if let modelOption {
      let selected =
        options.first { $0["id"] as? String == modelOption }?["currentValue"] as? String
      if let model, selected != model {
        throw LoomError("\(Diagnostic.model) · ACP 最终配置未确认请求的模型。")
      }
      return selected
    }
    return model ?? (setup["models"] as? JSON)?["currentModelId"] as? String
  }
  private static func missingSession(_ error: JSON, params: JSON) -> Bool {
    guard let id = params["sessionId"] as? String,
      (error["data"] as? JSON)?["sessionId"] as? String == id
    else { return false }
    if error["code"] as? Int == -32002 { return true }
    return error["code"] as? Int == -32602
      && error["message"] as? String == "Invalid params: session not found: " + id
  }
  func unsupported(_ id: Any) throws {
    try pipe.send([
      "jsonrpc": "2.0", "id": id,
      "error": ["code": -32601, "message": "Client capability unavailable"],
    ])
  }
  func initialize() throws -> [String: String] {
    let result = try request(
      "initialize",
      [
        "protocolVersion": 1, "clientInfo": ["name": "loom", "version": "1"],
        "clientCapabilities": JSON(),
      ])
    guard let version = result["protocolVersion"] as? NSNumber,
      CFGetTypeID(version) != CFBooleanGetTypeID(), version == 1,
      let caps = result["agentCapabilities"] as? JSON
    else {
      throw LoomError("此程序未协商 ACP v1。")
    }
    let info = result["agentInfo"] as? JSON
    return [
      "transport": "acp", "protocolVersion": "1",
      "agentName": String((info?["name"] as? String ?? "ACP").prefix(100)),
      "closeSession": String((caps["sessionCapabilities"] as? JSON)?["close"] is JSON),
      "resumeSession": String((caps["sessionCapabilities"] as? JSON)?["resume"] is JSON),
      "loadSession": String(caps["loadSession"] as? Bool == true),
    ]
  }
}
private struct ACPFailure: LocalizedError {
  let method: String, code: Int, category: String, missingSession: Bool
  var errorDescription: String? {
    code == -32000 ? "ACP 需要登录。请在对应 Agent 中登录后重试。" : "\(method) (\(code)): \(category)"
  }
}

extension AgentCall {
  func runACP(_ launcher: ACPLauncher, session: RuntimeSession) throws -> String {
    guard c.agent == .opencode || (writeAccess && c.kind == .chat) else {
      throw LoomError("此 ACP 启动器尚未验证只读能力。")
    }
    func check() throws {
      if cancellation.isCancelled { throw Stop.cancelled }
      if ProcessInfo.processInfo.systemUptime >= deadline { throw Stop.timeout }
    }
    let live = session.pipe != nil && session.nativeID != nil
    let pipe: Transport
    if let old = session.pipe, live {
      pipe = old
    } else {
      pipe = try launcher.start(
        agent: c.agent, executable: executable, directory: directory, snapshot: snapshot,
        access: access, check: check)
      session.pipe = pipe
    }

    var sid = live ? session.nativeID : nil
    var prompting = false
    var input = prompt
    var tools = [String: JSON]()
    let peer = ACPPeer(pipe: pipe) {
      try step(pipe) {
        if prompting, let sid {
          try pipe.send([
            "jsonrpc": "2.0", "method": "session/cancel", "params": ["sessionId": sid],
          ])
        }
      }
    }
    peer.receive = { method, params, id in
      if let id {
        guard method == "session/request_permission" else {
          try pipe.send([
            "jsonrpc": "2.0", "id": id,
            "error": ["code": -32601, "message": "Client capability unavailable"],
          ])
          return
        }
        try acpPermission(
          id: id, params: params,
          inTurn: prompting && sid != nil && params["sessionId"] as? String == sid, tools: tools,
          pipe: pipe)
        return
      }
      if method == "$/cancel_request", let requestID = params["requestId"],
        try permissions?.withdraw(key: permissionKey(requestID)) == true
      {
        try pipe.send([
          "jsonrpc": "2.0", "id": requestID, "result": ["outcome": ["outcome": "cancelled"]],
        ])
        return
      }
      guard prompting, method == "session/update", let sid, params["sessionId"] as? String == sid,
        let update = params["update"] as? JSON
      else { return }
      try acpUpdate(update, tools: &tools)
    }
    if !live {
      let caps = try peer.initialize()
      var setup: JSON?
      let params: JSON = ["cwd": directory.path, "mcpServers": []]
      if let resume, caps["resumeSession"] == "true" || caps["loadSession"] == "true" {
        do {
          setup = try peer.request(
            caps["resumeSession"] == "true" ? "session/resume" : "session/load",
            params.merging(["sessionId": resume]) { _, new in new })
          sid = resume
        } catch let error as ACPFailure where error.missingSession {
          // ACP RESOURCE_NOT_FOUND during load, before any prompt was sent.
        }
      }
      if setup == nil {
        if resume != nil {
          try publish(.replay("ACP session unavailable; replaying local history"))
          input = replayPrompt()
        }
        setup = try peer.request("session/new", params)
        sid = setup?["sessionId"] as? String
      }
      guard let sid, !sid.isEmpty, sid.utf8.count <= 1024, let setup else {
        throw LoomError("Invalid ACP session")
      }
      let selectedModel = try peer.configure(
        session: sid, setup: setup, model: c.model,
        mode: c.agent == .opencode ? OpenCode.profile : nil)
      if let selectedModel { try publish(.model(selectedModel)) }
    }
    guard let sid else { throw LoomError("Missing ACP session ID") }
    try publish(.runtime("\(live ? "reused" : "opened") pid=\(pipe.pid)"))
    try check()
    if c.agent == .opencode { input = "User question:\n" + input }  // Keep user text out of the ACP slash-command dispatcher.
    prompting = true
    let result = try peer.request(
      "session/prompt", ["sessionId": sid, "prompt": [["type": "text", "text": input]]])
    if let reason = pipe.interruptReason { throw reason }
    switch result["stopReason"] as? String {
    case "end_turn": return sid
    case "cancelled": throw Stop.agentCancelled
    default: throw LoomError("ACP 未正常完成回合 (\(result["stopReason"] as? String ?? "unknown"))。")
    }
  }

  private func acpLabel(_ raw: String) -> String {
    let clean = raw.unicodeScalars.prefix(160).filter {
      !CharacterSet.controlCharacters.contains($0) && !(0x202a...0x202e).contains($0.value)
        && !(0x2066...0x2069).contains($0.value)
    }
    return String(String.UnicodeScalarView(clean))
  }

  private func acpPermission(
    id: Any, params: JSON, inTurn: Bool, tools: [String: JSON], pipe: Transport
  ) throws {
    let choices = params["options"] as? [JSON] ?? []
    func option(_ kind: String) -> String? {
      let matching = choices.filter { $0["kind"] as? String == kind }
      guard matching.count == 1, let id = matching[0]["optionId"] as? String, !id.isEmpty,
        choices.filter({ $0["optionId"] as? String == id }).count == 1
      else { return nil }
      return id
    }
    func reply(_ allow: Bool) throws {
      if allow && cancellation.isCancelled { throw Stop.cancelled }
      let selected = option(allow ? "allow_once" : "reject_once")
      var outcome: JSON = ["outcome": "cancelled"]
      if !cancellation.isCancelled, pipe.interruptReason == nil, let selected {
        outcome = ["outcome": "selected", "optionId": selected]
      }
      try pipe.send(["jsonrpc": "2.0", "id": id, "result": ["outcome": outcome]])
    }
    guard inTurn,
      option("allow_once") != nil,
      let call = params["toolCall"] as? JSON, let key = call["toolCallId"] as? String
    else {
      try reply(false)
      return
    }
    let detail = (tools[key] ?? [:]).merging(call) { _, new in new }
    let reviewable =
      (detail["rawInput"] as? JSON)?.isEmpty == false
      || (detail["content"] as? [JSON])?.isEmpty == false
    try ask(
      id: id, tool: acpLabel(detail["title"] as? String ?? key),
      details: reviewable ? detail : nil, reply: reply)
  }

  private func acpUpdate(_ update: JSON, tools: inout [String: JSON]) throws {
    switch update["sessionUpdate"] as? String {
    case "current_mode_update" where c.agent == .opencode:
      guard update["currentModeId"] as? String == OpenCode.profile else {
        throw LoomError("OpenCode 已离开本回合的受限模式。")
      }
    case "config_option_update" where c.agent == .opencode:
      guard
        (update["configOptions"] as? [JSON])?.contains(where: {
          $0["category"] as? String == "mode" && $0["currentValue"] as? String == OpenCode.profile
        }) == true
      else { throw LoomError("OpenCode 配置更新未确认受限模式。") }
    case "agent_message_chunk":
      if let content = update["content"] as? JSON, content["type"] as? String == "text",
        let text = content["text"] as? String
      {
        try publish(.text(text))
      }
    case "plan":
      if let entries = update["entries"] as? [JSON] {
        try publish(.plan(entries.prefix(24).compactMap { $0["content"] as? String }.joined(separator: "\n")))
      }
    case "tool_call", "tool_call_update":
      guard let key = update["toolCallId"] as? String, !key.isEmpty, key.utf8.count <= 1024 else {
        throw LoomError("Invalid ACP tool call ID")
      }
      let isNew = tools[key] == nil
      let record = (tools[key] ?? [:]).merging(update) { _, new in new }
      let name = acpLabel(record["title"] as? String ?? record["kind"] as? String ?? "tool")
      let tool = ToolUpdate.acp(record, key: key, name: name)
      if isNew {
        var start = tool
        start.state = .running
        start.output = nil
        start.exitCode = nil
        try publish(.tool("toolStarted", start))
      } else if tool.state == .running {
        try publish(.tool("toolUpdated", tool))
      }
      if tool.state != .running {
        try publish(.tool("toolFinished", tool))
        tools.removeValue(forKey: key)
      } else {
        // Retain only fields needed for reviewing a subsequent permission request.
        guard tools.count < 1024 else { throw LoomError("ACP tool budget exceeded") }
        let preview = record.filter {
          ["title", "kind", "rawInput", "locations", "content", "toolCallId"].contains($0.key)
        }
        tools[key] =
          try JSONSerialization.data(withJSONObject: preview).count <= 16384
          ? preview : ["title": name]
      }
    default: break
    }
  }
}
