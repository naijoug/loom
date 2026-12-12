import CryptoKit
import Foundation

enum Update {
  case runtime(String)
  case model(String)
  case replay(String)
  case text(String)
  case tool(String, ToolUpdate)
  case plan(String)
  /// The turn's usage so far; fields left nil keep their stored value.
  case usage(TurnUsage)
}
struct AgentCall {
  let c: Conversation
  let snapshot: LaunchEnvironment
  let executable: URL
  let directory: URL
  let prompt: String
  let replayPrompt: () -> String
  let access: AccessMode
  var writeAccess: Bool { access.writable }
  let resume: String?
  let cancellation: Cancellation
  let deadline: TimeInterval
  var permissions: TurnPermissions? = nil
  var acpLauncher: ACPLauncher? = nil
  let tick: () throws -> Void
  let publish: (Update) throws -> Void

  func execute(session: RuntimeSession = RuntimeSession()) throws -> String {
    if let acpLauncher { return try runACP(acpLauncher, session: session) }
    switch c.agent {
    case .acp: throw LoomError("ACP 启动器未注册。")
    case .codex: return try codex(session)
    case .claude: return try claude(session)
    case .opencode: return try openCode()
    }
  }
  func step(_ pipe: Transport, interrupt: (() throws -> Void)? = nil) throws -> JSON? {
    try permissions?.pump()
    if cancellation.isCancelled || ProcessInfo.processInfo.systemUptime >= deadline {
      try pipe.beginStopping(cancellation.isCancelled ? .cancelled : .timeout, request: interrupt)
    }
    try tick()
    do { return try pipe.next() } catch {
      if let reason = pipe.interruptReason { throw reason }
      throw error
    }
  }
  private func codex(_ session: RuntimeSession) throws -> String {
    let args = Agent.codex.arguments(access: access)
    var pipe =
      try session.pipe
      ?? Transport(
        agent: .codex, executable: executable, arguments: args, cwd: directory, snapshot: snapshot)
    session.pipe = pipe
    var early = [JSON]()
    enum ResumeError: Error { case missingThread }
    func request(_ id: Int, _ method: String, _ params: JSON) throws -> JSON {
      try pipe.send(["id": id, "method": method, "params": params])
      while true {
        guard let obj = try step(pipe) else { continue }
        if obj["method"] != nil {
          if method == "turn/start",
            (obj["params"] as? JSON)?["threadId"] as? String == session.nativeID
          {
            guard early.count < 128 else {
              throw LoomError("Too many events before turn acknowledgement")
            }
            early.append(obj)
          } else {
            try rejectRequest(obj, pipe)
          }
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
    var input = prompt
    let policy = access == .ask || access == .auto ? "on-request" : "never"
    let reviewer = access == .auto ? "auto_review" : "user"
    let sandbox: (mode: String, type: String) =
      switch access {
      case .read: ("read-only", "readOnly")
      case .ask, .auto: ("workspace-write", "workspaceWrite")
      case .full: ("danger-full-access", "dangerFullAccess")
      }
    if session.nativeID == nil {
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
        session.pipe = pipe
        guard try handshake().isEmpty else {
          throw LoomError("Cannot isolate configured MCP servers")
        }
      }
      var params: JSON = [
        "cwd": directory.path, "approvalPolicy": policy, "approvalsReviewer": reviewer,
        "sandbox": sandbox.mode,
      ]
      if let model = c.model { params["model"] = model }
      if let resume { params["threadId"] = resume }
      let info: JSON
      do {
        info = try request(3, resume == nil ? "thread/start" : "thread/resume", params)
      } catch ResumeError.missingThread {
        // The resume request was rejected before turn/start. No model work has been submitted.
        try publish(
          .replay("The Codex thread is unavailable. Continuing with bounded Loom history."))
        input = replayPrompt()
        params.removeValue(forKey: "threadId")
        info = try request(6, "thread/start", params)
      }
      guard let thread = (info["thread"] as? JSON)?["id"] as? String,
        info["approvalPolicy"] as? String == policy,
        access != .auto || info["approvalsReviewer"] as? String == reviewer,
        (info["sandbox"] as? JSON)?["type"] as? String == sandbox.type
      else { throw LoomError("Codex did not grant the requested sandbox") }
      if let name = info["model"] as? String { try publish(.model(name)) }
      // A new thread starts from zero; a resumed one has totals Loom has not seen.
      session.codexTotal = params["threadId"] == nil ? TurnUsage() : nil
      session.nativeID = thread
      try publish(.runtime("opened pid=\(pipe.pid)"))
    } else {
      try publish(.runtime("reused pid=\(pipe.pid)"))
    }
    guard let thread = session.nativeID else { throw LoomError("Missing Codex thread") }
    let started = try request(
      session.rpcID(), "turn/start",
      ["threadId": thread, "input": [["type": "text", "text": input]]])
    guard let turn = (started["turn"] as? JSON)?["id"] as? String else {
      throw LoomError("Missing Codex turn id")
    }
    var streamed = Set<String>()
    var fileChanges = [String: Any]()
    let baseline = session.codexTotal
    var summed = TurnUsage()
    while true {
      guard
        let obj = try early.isEmpty
          ? step(
            pipe,
            interrupt: {
              try pipe.send([
                "id": session.rpcID(), "method": "turn/interrupt",
                "params": ["threadId": thread, "turnId": turn],
              ])
            }) : early.removeFirst()
      else { continue }
      if obj["method"] as? String == "serverRequest/resolved", let params = obj["params"] as? JSON,
        params["threadId"] as? String == thread, let id = params["requestId"]
      {
        try permissions?.withdraw(key: permissionKey(id))
        continue
      }
      if let id = obj["id"], let method = obj["method"] as? String {
        let command = method == "item/commandExecution/requestApproval"
        let changes = method == "item/fileChange/requestApproval"
        if command || changes {
          let p = obj["params"] as? JSON ?? [:]
          var details: JSON?
          if p["threadId"] as? String == thread, p["turnId"] as? String == turn,
            let item = p["itemId"] as? String
          {
            if command, let cmd = p["command"] as? String, !cmd.isEmpty {
              details = [
                "command": cmd, "cwd": p["cwd"] ?? directory.path,
                "reason": p["reason"] ?? NSNull(),
                "kind": p["kind"] ?? "command", "network": p["networkApprovalContext"] ?? NSNull(),
              ]
            }
            if changes, p["grantRoot"] == nil || p["grantRoot"] is NSNull,
              let preview = fileChanges[item]
            {
              details = ["cwd": directory.path, "changes": preview]
            }
          }
          try ask(id: id, tool: command ? "command" : "file change", details: details) { allow in
            try pipe.send(["id": id, "result": ["decision": allow ? "accept" : "decline"]])
          }
        } else {
          try rejectRequest(obj, pipe)
        }
        continue
      }
      guard let p = obj["params"] as? JSON, p["threadId"] as? String == thread else { continue }
      if let eventTurn = p["turnId"] as? String, eventTurn != turn { continue }
      switch obj["method"] as? String {
      case "item/agentMessage/delta":
        if let text = p["delta"] as? String {
          let id = p["itemId"] as? String ?? ""
          if !streamed.isEmpty && !streamed.contains(id) { try publish(.text("\n\n")) }
          streamed.insert(id)
          try publish(.text(text))
        }
      case "turn/plan/updated":
        if let steps = p["plan"] as? [JSON] {
          try publish(.plan(steps.prefix(24).compactMap { $0["step"] as? String }.joined(separator: "\n")))
        }
      case "item/started", "item/completed":
        guard let item = p["item"] as? JSON, let type = item["type"] as? String else { continue }
        let completed = obj["method"] as? String == "item/completed"
        if type == "fileChange", let id = item["id"] as? String {
          fileChanges[id] = completed ? nil : item["changes"]
        }
        if type == "agentMessage", completed, !streamed.contains(item["id"] as? String ?? ""),
          let text = item["text"] as? String
        {
          try publish(.text(text))
        }
        if !["agentMessage", "userMessage", "reasoning", "plan"].contains(type) {
          try publish(
            .tool(
              completed ? "toolFinished" : "toolStarted",
              .codex(item, type: type, completed: completed)))
        }
      case "thread/tokenUsage/updated":
        // `total` runs over the thread and `last` covers the latest model request.
        guard let report = p["tokenUsage"] as? JSON,
          let total = TurnUsage.codex(report["total"] as? JSON)
        else { continue }
        let last = TurnUsage.codex(report["last"] as? JSON)
        var used: TurnUsage
        if let baseline {
          used = total.since(baseline)
        } else {
          summed = summed + (last ?? TurnUsage())
          used = summed
        }
        session.codexTotal = total
        used.context = last?.input
        used.contextWindow = (report["modelContextWindow"] as? NSNumber)?.intValue
        try publish(.usage(used))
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
  func permissionKey(_ id: Any) throws -> String {
    Data(SHA256.hash(data: try JSONSerialization.data(withJSONObject: [id]))).base64EncodedString()
  }
  func ask(id: Any, tool: String, details: JSON?, reply: @escaping (Bool) throws -> Void)
    throws
  {
    // Full access answers every request the agent still raises; nobody is asked.
    if access == .full, c.kind == .chat {
      try publish(.runtime("auto-approved " + tool))
      try reply(true)
      return
    }
    guard let permissions else {
      try reply(false)
      return
    }
    let key = try permissionKey(id)
    var preview: String?
    if writeAccess, c.kind == .chat, let details {
      let bytes = try JSONSerialization.data(
        withJSONObject: details, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
      if bytes.count <= 16_384 {
        let text = String(decoding: bytes, as: UTF8.self)
        if !text.unicodeScalars.contains(where: {
          (0x7f...0x9f).contains($0.value) || (0x202a...0x202e).contains($0.value)
            || (0x2066...0x2069).contains($0.value)
        }) {
          preview = text
        }
      }
    }
    try permissions.request(key: key, tool: tool, detail: preview, reply: reply)
  }
  private func rejectRequest(_ obj: JSON, _ pipe: Transport) throws {
    if obj["method"] != nil, let id = obj["id"] {
      try pipe.send(["id": id, "error": ["code": -32601, "message": "Host operation unavailable"]])
    }
  }
  private func claude(_ sessionState: RuntimeSession) throws -> String {
    var args = Agent.claude.arguments(access: access)
    if let resume { args += ["--resume", resume] }
    if let model = c.model { args += ["--model", model] }
    // total_cost_usd runs over the process and includes spend restored by --resume.
    let costBaseline = sessionState.pipe == nil ? (resume == nil ? 0 : nil) : sessionState.claudeCost
    var context: Int?
    let pipe =
      try sessionState.pipe
      ?? Transport(
        agent: .claude, executable: executable, arguments: args, cwd: directory, snapshot: snapshot)
    sessionState.pipe = pipe
    let messageID = UUID().uuidString
    func submit() throws {
      try pipe.send([
        "type": "user", "uuid": messageID, "parent_tool_use_id": NSNull(),
        "message": ["role": "user", "content": prompt],
      ])
    }
    var submitted = sessionState.nativeID != nil
    if submitted {
      try submit()
    } else {
      try pipe.send([
        "type": "control_request", "request_id": "init", "request": ["subtype": "initialize"],
      ])
    }
    try publish(.runtime("\(submitted ? "reused":"opened") pid=\(pipe.pid)"))
    var session = sessionState.nativeID ?? ""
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
        if !submitted, r?["request_id"] as? String == "init" {
          guard r?["subtype"] as? String == "success" else {
            throw LoomError("Claude initialization failed")
          }
          submitted = true
          try submit()
        }
      case "control_cancel_request":
        if let id = obj["request_id"] as? String {
          try permissions?.withdraw(key: permissionKey(id))
        }
      case "control_request":
        if let id = obj["request_id"] as? String, let req = obj["request"] as? JSON,
          req["subtype"] as? String == "can_use_tool"
        {
          let tool = req["tool_name"] as? String ?? "unknown"
          let input = req["input"] as? JSON
          let scoped =
            submitted
            && (obj["session_id"] as? String == nil || sessionState.nativeID == nil
              || obj["session_id"] as? String == sessionState.nativeID)
          let target =
            tool == "Bash" ? input?["command"] as? String : input?["file_path"] as? String
          let details: JSON? =
            scoped && target?.isEmpty == false && ["Write", "Edit", "Bash"].contains(tool)
            ? ["cwd": directory.path, "input": input ?? [:]] : nil
          try ask(
            id: id, tool: ["Edit", "Write", "Bash"].contains(tool) ? tool : "unsupported tool",
            details: details
          ) { allow in
            let response: JSON =
              allow
              ? ["behavior": "allow", "updatedInput": input ?? [:]]
              : ["behavior": "deny", "message": "Host denied this operation"]
            try pipe.send([
              "type": "control_response",
              "response": ["subtype": "success", "request_id": id, "response": response],
            ])
          }
          continue
        }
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
          let usage = TurnUsage.claude((e["message"] as? JSON)?["usage"] as? JSON)
          context = usage?.input ?? context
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
            try publish(.tool("toolStarted", .claude(block, result: false)))
          case "tool_result":
            try publish(.tool("toolFinished", .claude(block, result: true)))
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
        if var used = TurnUsage.claude(obj["usage"] as? JSON) {
          // usage covers this turn only; cost and modelUsage are running totals.
          let cost = (obj["total_cost_usd"] as? NSNumber)?.doubleValue
          if let cost, let costBaseline, cost > costBaseline {
            used.costMicros = Int(((cost - costBaseline) * 1_000_000).rounded())
          }
          sessionState.claudeCost = cost
          used.context = context
          used.contextWindow = (obj["modelUsage"] as? JSON)?.values
            .compactMap { (($0 as? JSON)?["contextWindow"] as? NSNumber)?.intValue }.max()
          try publish(.usage(used))
        }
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
  func arguments(access: AccessMode) -> [String] {
    let writeAccess = access.writable
    switch self {
    case .acp: return []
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
