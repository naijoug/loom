import CryptoKit
import Foundation

/// Runs a turn through the Claude Code CLI in stream-json mode: parses assistant, tool and
/// result events into `Update`s and answers permission prompts through `ask`.

extension AgentCall {
  func claude(_ sessionState: RuntimeSession) throws -> String {
    var args = Agent.claude.arguments(access: access)
    if let resume { args += ["--resume", resume] }
    if let model = c.model { args += ["--model", model] }
    // --safe-mode turns CLAUDE.md off together with plugins and hooks, so pass the project's own
    // rules explicitly. Without a snapshot, resuming uses the current text of the file.
    let rules = ProjectRules.load(directory, preferring: ["CLAUDE.md", "AGENTS.md"])
    if let rules {
      args += [
        "--append-system-prompt", "# Project instructions (\(rules.name))\n" + rules.text,
        "--system-prompt-snapshot", "off",
      ]
    }
    // The prompt is fixed when the process starts; edited rules need a new one.
    if sessionState.pipe != nil, sessionState.projectRules != rules?.text {
      sessionState.close()
      sessionState.nativeID = nil
    }
    sessionState.projectRules = rules?.text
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
