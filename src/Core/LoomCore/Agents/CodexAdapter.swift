import CryptoKit
import Foundation

/// Runs a turn through `codex app-server` (JSON-RPC over stdio): starts or resumes a thread,
/// streams items into `Update`s and forwards approval requests to the permission broker.

extension AgentCall {
  func codex(_ session: RuntimeSession) throws -> String {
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
}
