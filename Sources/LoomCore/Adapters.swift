import Foundation

enum Update {
  case model(String)
  case replay(String)
  case text(String)
  case tool(String, String)
}
struct AgentCall {
  let c: Conversation
  let snapshot: LaunchEnvironment
  let executable: URL
  let directory: URL
  let prompt: String
  let replayPrompt: () -> String
  let writeAccess: Bool
  let resume: String?
  let cancellation: Cancellation
  let deadline: TimeInterval
  let tick: () throws -> Void
  let publish: (Update) throws -> Void

  func execute() throws -> String {
    switch c.agent {
    case .codex: return try codex()
    case .claude: return try claude()
    case .opencode: return try openCode()
    }
  }
  private func step(_ pipe: Transport, interrupt: (() throws -> Void)? = nil) throws -> JSON? {
    if cancellation.isCancelled || ProcessInfo.processInfo.systemUptime >= deadline {
      try pipe.beginStopping(cancellation.isCancelled ? .cancelled : .timeout, request: interrupt)
    }
    try tick()
    do { return try pipe.next() } catch {
      if let reason = pipe.interruptReason { throw reason }
      throw error
    }
  }
  private func codex() throws -> String {
    let args = Agent.codex.arguments(writeAccess: writeAccess)
    var pipe = try Transport(
      agent: .codex, executable: executable, arguments: args, cwd: directory, snapshot: snapshot)
    defer { pipe.close() }
    enum ResumeError: Error { case missingThread }
    func request(_ id: Int, _ method: String, _ params: JSON) throws -> JSON {
      try pipe.send(["id": id, "method": method, "params": params])
      while true {
        guard let obj = try step(pipe) else { continue }
        if obj["method"] != nil {
          try rejectRequest(obj, pipe)
          continue
        }
        guard obj["id"] as? Int == id else { continue }
        guard let result = obj["result"] as? JSON else {
          if method == "thread/resume", let resume, let error = obj["error"] as? JSON,
            error["code"] as? Int == -32600,
            error["message"] as? String == "no rollout found for thread id " + resume
          {
            throw ResumeError.missingThread
          }
          throw LoomError("\(method): " + safeDiagnostic(String(describing: obj["error"])))
        }
        return result
      }
    }
    func handshake() throws -> JSON {
      _ = try request(1, "initialize", ["clientInfo": ["name": "loom", "version": "1"]])
      try pipe.send(["method": "initialized"])
      let config = try request(2, "config/read", ["cwd": directory.path, "includeLayers": false])
      guard let effective = config["config"] as? JSON else {
        throw LoomError("Cannot verify Codex configuration")
      }
      guard let supplied = effective["mcp_servers"], !(supplied is NSNull) else { return [:] }
      guard let servers = supplied as? JSON else {
        throw LoomError("Unrecognized MCP configuration")
      }
      return servers.filter { ($0.value as? JSON)?["enabled"] as? Bool != false }
    }
    let servers = try handshake()
    if !servers.isEmpty {
      var isolated = args
      for name in servers.keys.sorted() {
        guard name.range(of: "^[a-zA-Z0-9_-]+$", options: .regularExpression) != nil else {
          throw LoomError("Unsupported MCP configuration key")
        }
        isolated += ["-c", "mcp_servers.\(name).enabled=false"]
      }
      pipe.close()
      pipe = try Transport(
        agent: .codex, executable: executable, arguments: isolated, cwd: directory,
        snapshot: snapshot)
      guard try handshake().isEmpty else {
        throw LoomError("Cannot isolate configured MCP servers")
      }
    }
    var params: JSON = [
      "cwd": directory.path, "approvalPolicy": "never",
      "sandbox": writeAccess ? "workspace-write" : "read-only",
    ]
    if let model = c.model { params["model"] = model }
    if let resume { params["threadId"] = resume }
    var input = prompt
    let info: JSON
    do {
      info = try request(3, resume == nil ? "thread/start" : "thread/resume", params)
    } catch ResumeError.missingThread {
      // The resume request was rejected before turn/start. No model work has been submitted.
      try publish(.replay("The Codex thread is unavailable. Continuing with bounded Loom history."))
      input = replayPrompt()
      params.removeValue(forKey: "threadId")
      info = try request(6, "thread/start", params)
    }
    guard let thread = (info["thread"] as? JSON)?["id"] as? String,
      info["approvalPolicy"] as? String == "never",
      (info["sandbox"] as? JSON)?["type"] as? String
        == (writeAccess ? "workspaceWrite" : "readOnly")
    else { throw LoomError("Codex did not grant the requested sandbox") }
    if let name = info["model"] as? String { try publish(.model(name)) }
    let started = try request(
      4, "turn/start", ["threadId": thread, "input": [["type": "text", "text": input]]])
    guard let turn = (started["turn"] as? JSON)?["id"] as? String else {
      throw LoomError("Missing Codex turn id")
    }
    var streamed = Set<String>()
    while true {
      guard
        let obj = try step(
          pipe,
          interrupt: {
            try pipe.send([
              "id": 5, "method": "turn/interrupt", "params": ["threadId": thread, "turnId": turn],
            ])
          })
      else { continue }
      try rejectRequest(obj, pipe)
      guard let p = obj["params"] as? JSON, p["threadId"] as? String == thread else { continue }
      switch obj["method"] as? String {
      case "item/agentMessage/delta":
        if let text = p["delta"] as? String {
          let id = p["itemId"] as? String ?? ""
          if !streamed.isEmpty && !streamed.contains(id) { try publish(.text("\n\n")) }
          streamed.insert(id)
          try publish(.text(text))
        }
      case "item/started", "item/completed":
        guard let item = p["item"] as? JSON, let type = item["type"] as? String else { continue }
        let completed = obj["method"] as? String == "item/completed"
        if type == "agentMessage", completed, !streamed.contains(item["id"] as? String ?? ""),
          let text = item["text"] as? String
        {
          try publish(.text(text))
        }
        if !["agentMessage", "userMessage", "reasoning", "plan"].contains(type) {
          try publish(
            .tool(
              completed ? "toolFinished" : "toolStarted",
              type + " · " + (item["id"] as? String ?? "")))
        }
      case "turn/completed":
        guard let result = p["turn"] as? JSON, result["id"] as? String == turn else { continue }
        if let reason = pipe.interruptReason { throw reason }
        guard result["status"] as? String == "completed" else {
          throw LoomError(safeDiagnostic(String(describing: result["error"])))
        }
        return thread
      default: break
      }
    }
  }
  private func rejectRequest(_ obj: JSON, _ pipe: Transport) throws {
    if obj["method"] != nil, let id = obj["id"] {
      try pipe.send(["id": id, "error": ["code": -32601, "message": "Host operation unavailable"]])
    }
  }
  private func claude() throws -> String {
    var args = Agent.claude.arguments(writeAccess: writeAccess)
    if let resume { args += ["--resume", resume] }
    if let model = c.model { args += ["--model", model] }
    let pipe = try Transport(
      agent: .claude, executable: executable, arguments: args, cwd: directory, snapshot: snapshot)
    defer { pipe.close() }
    try pipe.send([
      "type": "control_request", "request_id": "init", "request": ["subtype": "initialize"],
    ])
    var submitted = false
    var session = ""
    var streamedBlocks = [Int: String]()
    var hasText = false
    while true {
      guard
        let obj = try step(
          pipe,
          interrupt: submitted
            ? {
              try pipe.send([
                "type": "control_request", "request_id": "stop",
                "request": ["subtype": "interrupt"],
              ])
            } : nil)
      else { continue }
      if let id = obj["session_id"] as? String { session = id }
      switch obj["type"] as? String {
      case "control_response":
        let r = obj["response"] as? JSON
        if r?["request_id"] as? String == "init" {
          guard r?["subtype"] as? String == "success" else {
            throw LoomError("Claude initialization failed")
          }
          submitted = true
          try pipe.send([
            "type": "user", "parent_tool_use_id": NSNull(),
            "message": ["role": "user", "content": prompt],
          ])
        }
      case "control_request":
        try pipe.send([
          "type": "control_response",
          "response": [
            "subtype": "error", "request_id": obj["request_id"] ?? "",
            "error": "Host operation unavailable",
          ],
        ])
      case "stream_event":
        guard let e = obj["event"] as? JSON else { continue }
        if e["type"] as? String == "message_start" {
          streamedBlocks.removeAll(keepingCapacity: true)
        }
        if let d = e["delta"] as? JSON, let text = d["text"] as? String {
          streamedBlocks[e["index"] as? Int ?? 0, default: ""] += text
          hasText = true
          try publish(.text(text))
        }
      case "assistant", "user":
        if let name = (obj["message"] as? JSON)?["model"] as? String { try publish(.model(name)) }
        let blocks = (obj["message"] as? JSON)?["content"] as? [JSON] ?? []
        for (index, block) in blocks.enumerated() {
          switch block["type"] as? String {
          case "tool_use":
            try publish(
              .tool(
                "toolStarted",
                (block["name"] as? String ?? "tool") + " · " + (block["id"] as? String ?? "")))
          case "tool_result":
            try publish(
              .tool("toolFinished", "tool result · " + (block["tool_use_id"] as? String ?? "")))
          case "text" where obj["type"] as? String == "assistant":
            if let t = block["text"] as? String {
              hasText = true
              let prefix = streamedBlocks[index] ?? ""
              // Some Claude versions send one finalized block per assistant frame.
              if !prefix.isEmpty && t.hasPrefix(prefix) {
                let suffix = String(t.dropFirst(prefix.count))
                if !suffix.isEmpty { try publish(.text(suffix)) }
              } else if !streamedBlocks.values.contains(t) {
                try publish(.text(t))
              }
            }
          default: break
          }
        }
      case "result":
        let result = obj["result"] as? String ?? ""
        if let reason = pipe.interruptReason {
          if !hasText && obj["subtype"] as? String == "success" && !result.isEmpty {
            try publish(.text(result))
          }
          throw reason
        }
        guard obj["subtype"] as? String == "success", obj["is_error"] as? Bool != true else {
          throw LoomError(safeDiagnostic(result))
        }
        if !hasText && !result.isEmpty { try publish(.text(result)) }
        guard !session.isEmpty else { throw LoomError("Missing Claude session id") }
        return session
      default: break
      }
    }
  }
}

extension Agent {
  func arguments(writeAccess: Bool) -> [String] {
    switch self {
    case .opencode: return ["run", "--standalone", "--format", "json", "--agent", OpenCode.profile]
    case .codex:
      return [
        "app-server", "--listen", "stdio://", "--disable", "hooks", "--disable", "plugins",
        "--disable", "apps", "--disable", "multi_agent", "--disable", "multi_agent_v2",
      ]
    case .claude:
      let tools = writeAccess ? "Read,Glob,Grep,Edit,Write" : "Read,Glob,Grep"
      return [
        "-p", "--verbose", "--input-format", "stream-json", "--output-format", "stream-json",
        "--include-partial-messages", "--restricted", "--safe-mode", "--strict-mcp-config",
        "--tools", tools, "--allowedTools", tools, "--permission-mode", "dontAsk",
      ]
    }
  }
  /// Verify executable discovery and the actual protocol handshake without sending a model prompt.
  public func diagnose(executable: URL) throws -> String {
    try diagnose(executable: executable, snapshot: .fast)
  }
  func diagnose(executable: URL, snapshot: LaunchEnvironment) throws -> String {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    if self == .opencode {
      let deadline = ProcessInfo.processInfo.systemUptime + 12
      try OpenCode.verify(executable: executable, cwd: root, snapshot: snapshot, writeAccess: false)
      {
        if ProcessInfo.processInfo.systemUptime > deadline {
          throw LoomError("OpenCode connection check timed out")
        }
      }
      return executable.path
    }
    let pipe = try Transport(
      agent: self, executable: executable, arguments: arguments(writeAccess: false), cwd: root,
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
