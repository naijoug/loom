import Foundation

/// A Loom Agent native session: the kept messages plus pi-style compaction state.
/// Messages before the last compaction live only in `summary` (Loom's own turn history in
/// SQLite still holds every question and answer).
struct LoomSession: Codable, Equatable {
  var version = 2
  var summary: String?
  /// Files read and changed in the summarized part, carried across compactions as in pi.
  var readFiles = [String]()
  var modifiedFiles = [String]()
  var compactions = 0
  var messages = [LoomMessage]()

  init(messages: [LoomMessage] = []) { self.messages = messages }

  /// Version 1 files were a bare message array.
  init(from decoder: Decoder) throws {
    if let messages = try? [LoomMessage](from: decoder) {
      self.messages = messages
      return
    }
    let c = try decoder.container(keyedBy: CodingKeys.self)
    version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 2
    summary = try c.decodeIfPresent(String.self, forKey: .summary)
    readFiles = try c.decodeIfPresent([String].self, forKey: .readFiles) ?? []
    modifiedFiles = try c.decodeIfPresent([String].self, forKey: .modifiedFiles) ?? []
    compactions = try c.decodeIfPresent(Int.self, forKey: .compactions) ?? 0
    messages = try c.decodeIfPresent([LoomMessage].self, forKey: .messages) ?? []
  }

  /// What the model receives: the summary leads the first kept user message (or stands alone).
  var context: [LoomMessage] {
    guard let summary else { return messages }
    let note =
      "The conversation before this point was compacted into the following summary:\n<summary>\n"
      + summary + "\n</summary>"
    var out = messages
    if let first = out.first, first.role == .user {
      out[0].text = note + "\n\n" + first.text
    } else {
      out.insert(LoomMessage(role: .user, text: note), at: 0)
    }
    return out
  }
}

/// pi's compaction: when the next request would leave less than `reserve` tokens of the window,
/// summarize everything before a cut point that keeps the newest ~`keepRecent` tokens, using a
/// fixed structure, and continue from summary + kept messages.
struct LoomCompactor {
  static let reserve = 16_384
  static let keepRecent = 20_000
  static let toolResultLimit = 2_000

  let window: Int
  var keep: Int { min(Self.keepRecent, window * 3 / 10) }
  var threshold: Int { max(window - Self.reserve, window / 2) }

  /// pi estimates tokens as characters / 4.
  static func tokens(_ m: LoomMessage) -> Int {
    (m.text.count + (m.calls ?? []).reduce(0) { $0 + $1.name.count + $1.arguments.count }) / 4 + 4
  }
  static func tokens(_ ms: [LoomMessage]) -> Int { ms.reduce(0) { $0 + tokens($1) } }

  /// First kept index: the newest messages within `keep` tokens, never starting at a tool
  /// result, which must stay with its call. nil when nothing before it is worth summarizing.
  func cut(_ messages: [LoomMessage]) -> Int? {
    var size = 0
    var index = messages.count
    while index > 0 {
      let next = size + Self.tokens(messages[index - 1])
      if next > keep { break }
      size = next
      index -= 1
    }
    // Always keep the newest message, even if it alone exceeds the budget.
    index = min(index, messages.count - 1)
    // Valid cut points are user and assistant messages, as in pi; a long exchange may be
    // split at an assistant message.
    guard let start = messages[index...].firstIndex(where: { $0.role != .tool }) else { return nil }
    return start > 0 ? start : nil
  }

  /// pi's serialization, so the model summarizes instead of continuing the conversation.
  static func serialize(_ messages: [LoomMessage]) -> String {
    messages.map { m -> String in
      switch m.role {
      case .user: return "[User]: " + m.text
      case .assistant:
        var lines = [String]()
        if !m.text.isEmpty { lines.append("[Assistant]: " + m.text) }
        if let calls = m.calls, !calls.isEmpty {
          lines.append(
            "[Assistant tool calls]: "
              + calls.map { "\($0.name)(\($0.arguments.prefix(300)))" }.joined(separator: "; "))
        }
        return lines.joined(separator: "\n")
      case .tool:
        let text = m.text
        guard text.count > toolResultLimit else { return "[Tool result]: " + text }
        return "[Tool result]: " + text.prefix(toolResultLimit)
          + "\n…[\(text.count - toolResultLimit) more characters truncated]"
      }
    }.joined(separator: "\n\n")
  }

  /// Paths named by file tools in these messages.
  static func fileOps(_ messages: [LoomMessage]) -> (read: [String], modified: [String]) {
    var read = [String](), modified = [String]()
    for call in messages.flatMap({ $0.calls ?? [] }) {
      guard
        let args = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? JSON,
        let path = (args["file_path"] ?? args["path"]) as? String, !path.isEmpty
      else { continue }
      if ["Edit", "Write"].contains(call.name) {
        if !modified.contains(path) { modified.append(path) }
      } else if call.name == "Read", !read.contains(path) {
        read.append(path)
      }
    }
    return (read, modified)
  }

  static let instructions = """
    You compress a coding agent's conversation so the agent can continue the work from your summary alone.
    Write exactly these Markdown sections, keeping every fact needed to continue (paths, names, commands, errors, numbers). Omit chit-chat. Write in the language the user used.

    ## Goal
    [What the user is trying to accomplish]

    ## Constraints & Preferences
    - [Requirements and preferences the user stated]

    ## Progress
    ### Done
    - [x] [Completed tasks]

    ### In Progress
    - [ ] [Current work]

    ### Blocked
    - [Issues, if any]

    ## Key Decisions
    - **[Decision]**: [Rationale]

    ## Next Steps
    1. [What should happen next]

    ## Critical Context
    - [Data needed to continue: exact paths, identifiers, error messages, values]
    """

  /// Summarize `messages` (and fold in `previous`). Returns the summary with file lists.
  func summarize(
    _ messages: [LoomMessage], previous: LoomSession, focus: String?, client: ModelClient,
    model: String, poll: () throws -> Void
  ) throws -> (text: String, read: [String], modified: [String], usage: TurnUsage) {
    // Keep the request itself inside the window: drop the oldest serialized text first.
    var transcript = Self.serialize(messages)
    let budget = max(8_000, (window - 8_192) * 3)
    if transcript.count > budget { transcript = "…[earlier part omitted]\n\n" + transcript.suffix(budget) }
    var request = ""
    if let summary = previous.summary {
      request += "Summary of the conversation so far:\n<previous-summary>\n\(summary)\n</previous-summary>\n\n"
        + "Update it with the newer messages below; keep what is still true.\n\n"
    }
    request += "<conversation>\n\(transcript)\n</conversation>"
    if let focus, !focus.isEmpty { request += "\n\nFocus the summary on: \(focus)" }
    var client = client
    client.maxTokens = 8_192
    var text = ""
    let reply = try client.stream(
      model: model, system: Self.instructions,
      messages: [LoomMessage(role: .user, text: request)], tools: [],
      onText: { text += $0 }, poll: poll)
    let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty else { throw LoomError("压缩上下文时模型没有返回摘要") }
    let ops = Self.fileOps(messages)
    let read = (previous.readFiles + ops.read).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    let modified = (previous.modifiedFiles + ops.modified).reduce(into: [String]()) {
      if !$0.contains($1) { $0.append($1) }
    }
    return (body, read, modified, reply.usage)
  }

  static func withFiles(_ summary: String, read: [String], modified: [String]) -> String {
    var out = summary
    let onlyRead = read.filter { !modified.contains($0) }
    if !onlyRead.isEmpty { out += "\n\n<read-files>\n" + onlyRead.joined(separator: "\n") + "\n</read-files>" }
    if !modified.isEmpty { out += "\n\n<modified-files>\n" + modified.joined(separator: "\n") + "\n</modified-files>" }
    return out
  }
}

/// A provider said the prompt does not fit the model's context window.
struct ContextOverflow: LocalizedError {
  let message: String
  var errorDescription: String? { message }

  static func matches(status: Int, message: String?) -> Bool {
    guard [400, 413, 422].contains(status) else { return false }
    let text = (message ?? "").lowercased()
    return status == 413
      || ["context length", "context window", "maximum context", "too many tokens", "prompt is too long",
          "input is too long", "context_length_exceeded", "exceeds the maximum"].contains { text.contains($0) }
  }
}
