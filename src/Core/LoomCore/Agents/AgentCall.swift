import CryptoKit
import Foundation

/// One agent turn as the runtime sees it: inputs, cancellation, the permission bridge and the
/// `Update` stream. `execute` picks the adapter (Codex, Claude, OpenCode, ACP or the built-in Loom Agent), each in its own file.

enum Update {
  case runtime(String)
  case model(String)
  case replay(String)
  case text(String)
  case tool(String, ToolUpdate)
  case plan(String)
  /// A steering message the user sent while the turn ran; it joined the conversation here.
  case steer(String)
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
  var loom: LoomAgentSetup? = nil
  /// Drains steering messages; `true` closes steering when nothing is waiting.
  var steering: ((Bool) -> [String])? = nil
  let tick: () throws -> Void
  let publish: (Update) throws -> Void

  func execute(session: RuntimeSession = RuntimeSession()) throws -> String {
    if let acpLauncher { return try runACP(acpLauncher, session: session) }
    switch c.agent {
    case .loom:
      guard let loom else { throw LoomError("Loom Agent 缺少模型服务商设置。") }
      return try runLoomAgent(loom)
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
  func rejectRequest(_ obj: JSON, _ pipe: Transport) throws {
    if obj["method"] != nil, let id = obj["id"] {
      try pipe.send(["id": id, "error": ["code": -32601, "message": "Host operation unavailable"]])
    }
  }
}
