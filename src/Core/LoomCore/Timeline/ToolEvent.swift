import Foundation
import CryptoKit

/// Only these display fields cross the storage boundary. Never encode a protocol payload.
public struct ToolEvent: Codable, Equatable {
  public enum State: String, Codable { case running, succeeded, failed, unknown, missing }
  public var id: Int
  public var name: String
  public var state: State
  public var target: String?
  public var output: String?
  public var exitCode: Int?
  public var changes: String?
  public var truncated = false
  public var time: Double
  public var duration: Double?
  public var identified: Bool

  mutating func merge(_ next: ToolEvent) {
    if next.name != "tool" && next.name != "tool result" { name = next.name }
    if let value = next.target { target = value }
    if let value = next.output { output = value }
    changes = next.changes ?? changes
    exitCode = next.exitCode ?? exitCode
    truncated = truncated || next.truncated
    // Late starts and duplicate completions cannot reopen a finished tool.
    if state == .running || (state == .unknown && next.state != .running) || next.state == .failed {
      if state == .running && next.state != .running { duration = max(0, next.time - time) }
      state = next.state
    }
  }
}

/// Adapter-local candidate. Only the allowlisted strings below may become previews.
struct ToolUpdate {
  let key: String?
  let name: String
  var state: ToolEvent.State
  var command: String?
  var path: String?
  var output: String?
  var exitCode: Int?
  var changes: String?

  static func result(_ status: String?, code: Int?) -> ToolEvent.State {
    if let code, code != 0 { return .failed }
    switch status {
    case "failed", "error", "declined", "cancelled", "canceled", "interrupted": return .failed
    case "completed", "success", "succeeded": return .succeeded
    default: return code == 0 ? .succeeded : .unknown
    }
  }

  static func codex(_ item: JSON, type: String, completed: Bool) -> Self {
    let code = item["exitCode"] as? Int
    var update = Self(
      key: item["id"] as? String, name: type,
      state: completed ? result(item["status"] as? String, code: code) : .running)
    if type == "commandExecution" {
      update.command = item["command"] as? String
      update.exitCode = code
      // aggregatedOutput can contain stderr. Do not persist the combined stream.
      update.output = item["stdout"] as? String
    } else if type == "fileChange", let files = item["changes"] as? [JSON] {
      update.path = files.first?["path"] as? String
      let diffs = files.compactMap { $0["diff"] as? String }
      update.changes = stats(diffs, count: files.count)
    }
    return update
  }

  static func stats(_ diffs: [String], count: Int) -> String? {
    guard count > 0 else { return nil }
    var plus = 0, minus = 0
    for diff in diffs {
      for line in diff.split(separator: "\n") {
        if line.hasPrefix("+") && !line.hasPrefix("+++") { plus += 1 }
        if line.hasPrefix("-") && !line.hasPrefix("---") { minus += 1 }
      }
    }
    return "\(count) 个文件" + (plus + minus > 0 ? " · +\(plus) −\(minus)" : "")
  }

  static func claude(_ block: JSON, result: Bool) -> Self {
    if result {
      let failed = block["is_error"] as? Bool == true
      return Self(key: block["tool_use_id"] as? String, name: "tool result",
        state: failed ? .failed : .succeeded,
        output: failed ? nil : block["content"] as? String)
    }
    let input = block["input"] as? JSON ?? [:]
    return Self(key: block["id"] as? String, name: block["name"] as? String ?? "tool",
      state: .running, command: input["command"] as? String,
      path: (input["file_path"] ?? input["path"]) as? String)
  }

  static func acp(_ record: JSON, key: String, name: String) -> Self {
    let input = record["rawInput"] as? JSON
    let output = record["rawOutput"] as? JSON
    let code = output?["exitCode"] as? Int
    let status = record["status"] as? String
    let state: ToolEvent.State = ["completed", "failed", "cancelled"].contains(status ?? "")
      ? result(status, code: code) : .running
    let location = (record["locations"] as? [JSON])?.first?["path"] as? String
    return Self(key: key, name: name, state: state, command: input?["command"] as? String,
      path: location ?? input?["path"] as? String, output: output?["stdout"] as? String, exitCode: code)
  }

  static func openCode(_ part: JSON) -> Self {
    let state = part["state"] as? JSON ?? [:]
    let input = state["input"] as? JSON
    let code = (state["metadata"] as? JSON)?["exit"] as? Int
    return Self(
      key: (part["callID"] ?? part["callId"] ?? part["id"]) as? String,
      name: part["tool"] as? String ?? "tool",
      state: result(state["status"] as? String, code: code),
      command: input?["command"] as? String, path: input?["filePath"] as? String,
      output: state["output"] as? String, exitCode: code)
  }
}

/// One instance per turn. IDs are matched before display truncation, including across
/// a resume fallback. Do not retain arbitrary-sized provider strings as dictionary keys.
struct ToolRecorder {
  private var keys: [Data: Int] = [:]
  private var next = 0
  private var used: [Int: Int] = [:]
  private var total = 0
  mutating func newAttempt() { keys.removeAll() }

  static func safe(_ value: String) -> Bool {
    guard !value.isEmpty, value.utf8.count <= 16_384 else { return false }
    let lower = value.lowercased()
    let sensitive = ["secret", "token", "password", "passwd", "credential", "authorization",
      "bearer", "cookie", "private key", "api_key", "api-key", "apikey", ".env",
      "sk-", "ghp_", "github_pat_", "xox", "akia", "://", "/users/", "/home/", ".ssh",
      "access_key", "access-key", "-----begin", "keychain", "sessionid"]
    return !sensitive.contains(where: lower.contains)
      && value.range(of: #"[A-Za-z0-9_+/=-]{36,}|[\x00-\x08\x0b-\x1f\x7f]|\p{Cf}"#,
        options: .regularExpression) == nil
  }

  static func short(_ value: String, fallback: String) -> String {
    guard safe(value), value.utf8.count <= 160,
      value.range(of: #"^[\p{L}\p{N} _.:/+()\-]+$"#, options: .regularExpression) != nil
    else { return fallback }
    return value
  }

  // Restrict stdout to recognizable build/test summaries. Never show file bodies,
  // arbitrary tool JSON, stderr, shell environments or the contents of patches.
  private static func summary(_ text: String?) -> String? {
    guard let text, safe(text) else { return nil }
    let lines = text.split(separator: "\n").filter {
      $0.range(of: #"^(Build (complete!|succeeded|failed)|Tests? (passed|failed)|Executed [0-9]+ tests?)[\p{L}0-9 .,!():-]*$"#,
        options: .regularExpression) != nil
    }
    return lines.isEmpty ? nil : lines.joined(separator: "\n")
  }

  private static func target(_ u: ToolUpdate, root: URL) -> String? {
    if let command = u.command {
      guard safe(command), !command.contains(" /"), !command.contains("../"),
        command.range(of: #"^[\p{L}\p{N}_./: +@\-]+$"#, options: .regularExpression) != nil,
        let executable = command.split(separator: " ").first,
        ["swift", "git", "ls", "pwd", "rg", "grep", "cat", "xcodebuild", "make", "cargo",
          "npm", "pnpm", "python3", "go", "pytest", "node", "find", "sed", "head", "tail"]
          .contains(String(executable))
      else { return nil }
      return command
    }
    guard var path = u.path, path.utf8.count <= 4096 else { return nil }
    let prefix = root.path + "/"
    if path.hasPrefix(prefix) { path.removeFirst(prefix.count) }
    guard !path.hasPrefix("/"), !path.hasPrefix("~"), !path.split(separator: "/").contains(".."),
      safe(path), path.range(of: #"^[\p{L}\p{N}_./ +\-]+$"#, options: .regularExpression) != nil
    else { return nil }
    return path
  }

  mutating func record(_ u: ToolUpdate, root: URL) -> (label: String, event: ToolEvent) {
    let key = u.key.flatMap { $0.isEmpty ? nil : $0 }
    let hash = key.map { Data(SHA256.hash(data: Data($0.utf8))) }
    let id: Int
    if let hash, let known = keys[hash] { id = known }
    else {
      next += 1
      id = next
      if let hash { keys[hash] = id }
    }
    let name = Self.short(u.name, fallback: "tool")
    let suffix = key.map { UUID(uuidString: $0) != nil ? $0 : Self.short($0, fallback: "…") } ?? ""
    let label = key == nil ? name : String("\(name) · \(suffix)".prefix(256))
    var event = ToolEvent(id: id, name: name, state: u.state, exitCode: u.exitCode,
      changes: u.changes, time: Date().timeIntervalSince1970, identified: key != nil)
    let allowance = min(4096 - used[id, default: 0], 262144 - total)
    var left = allowance
    func preview(_ s: String?) -> String? {
      guard let s else { return nil }
      var data = s.utf8.prefix(left)
      while !data.isEmpty && String(bytes: data, encoding: .utf8) == nil { data = data.dropLast() }
      if data.count < s.utf8.count { event.truncated = true }
      left -= data.count
      return data.isEmpty ? nil : String(decoding: data, as: UTF8.self)
    }
    event.target = preview(Self.target(u, root: root))
    event.output = preview(Self.summary(u.output))
    used[id, default: 0] += allowance - left
    total += allowance - left
    return (label, event)
  }
}
