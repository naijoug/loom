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
    // Codex parses each shell command into actions; their commands are already unwrapped
    // from the `/bin/zsh -lc` launcher and name the files they touch.
    let actions = type == "commandExecution" ? item["commandActions"] as? [JSON] ?? [] : []
    let kinds = Set(actions.compactMap { $0["type"] as? String })
    let name = kinds.count == 1 && ["read", "search", "listFiles"].contains(kinds.first!)
      ? kinds.first! : type
    var update = Self(
      key: item["id"] as? String, name: name,
      state: completed ? result(item["status"] as? String, code: code) : .running)
    if type == "commandExecution" {
      let parsed = actions.compactMap { $0["command"] as? String }.filter { !$0.isEmpty }
      update.command = parsed.isEmpty || parsed.count != actions.count
        ? item["command"] as? String : parsed.joined(separator: " && ")
      update.exitCode = code
      // aggregatedOutput can contain stderr. Do not persist the combined stream.
      update.output = item["stdout"] as? String
    } else if type == "fileChange", let files = item["changes"] as? [JSON] {
      update.path = files.first?["path"] as? String
      let diffs = files.compactMap { $0["diff"] as? String }
      update.changes = stats(diffs, count: files.count)
    } else if type == "webSearch" {
      // Codex reports opened pages as searches too; the action tells them apart.
      let action = item["action"] as? JSON
      if let page = (action?["url"] as? String).flatMap(page) {
        return Self(key: update.key, name: "fetch", state: update.state, command: page)
      }
      let query = [action?["query"], (action?["queries"] as? [String])?.first, item["query"]]
        .compactMap { $0 as? String }.first { !$0.isEmpty }
      update.command = query
    }
    return update
  }

  /// Site and path of a page. Parameters can carry personal data, so they are never shown.
  static func page(_ url: String) -> String? {
    guard let parts = URLComponents(string: url), let host = parts.host else { return nil }
    let root = URL(fileURLWithPath: "/nonexistent")
    let path = parts.path == "/" ? "" : parts.path
    return [host + path, host].first { ToolRecorder.displayCommand($0, root: root) == $0 }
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
    let name = block["name"] as? String ?? "tool"
    // Searches name a pattern rather than a file; it goes through the command display checks.
    let pattern = ["Grep", "Glob"].contains(name) ? (input["pattern"] as? String).map {
      [name == "Grep" ? "grep" : "glob", $0, input["path"] as? String].compactMap { $0 }
        .joined(separator: " ")
    } : nil
    return Self(key: block["id"] as? String, name: name,
      state: .running, command: input["command"] as? String ?? pattern,
      path: pattern == nil ? (input["file_path"] ?? input["path"]) as? String : nil)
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

  /// Project roots as agents may report them. `/tmp` and `/var` resolve through `/private`.
  private static func roots(_ root: URL) -> [String] {
    var paths = [root.path, root.resolvingSymlinksInPath().path]
    if root.path.hasPrefix("/private/") { paths.append(String(root.path.dropFirst(8))) }
    else { paths.append("/private" + root.path) }
    return Array(Set(paths)).sorted { $0.count > $1.count }
  }

  /// Strips a login-shell launcher such as `/bin/zsh -lc '…'` down to the command it runs.
  static func unwrapShell(_ command: String) -> String {
    let pattern = #"^(?:/usr)?(?:/bin/)?(?:ba|z)?sh\s+-l?c\s+(['"])([\s\S]*)\1$"#
    guard let match = command.range(of: pattern, options: .regularExpression) else { return command }
    var inner = String(command[match])
    inner = inner.replacingOccurrences(of: #"^\S+\s+-l?c\s+"#, with: "", options: .regularExpression)
    guard inner.count >= 2 else { return command }
    let quote = inner.first!
    inner = String(inner.dropFirst().dropLast())
    if quote == "'" { inner = inner.replacingOccurrences(of: #"'\''"#, with: "'") }
    return inner
  }

  static func displayCommand(_ raw: String, root: URL) -> String? {
    var command = unwrapShell(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    for prefix in roots(root) {
      command = command.replacingOccurrences(of: prefix + "/", with: "")
        .replacingOccurrences(of: prefix, with: ".")
    }
    // Heredocs and multi-line scripts carry file bodies; show only what launched them.
    let full = !command.contains("<<") && !command.contains("\n") && !command.contains("../")
      && command.utf8.count <= 2048
      && command.range(of: #"^[\p{L}\p{N}_./: +@\-'"=,|&;<>*?\[\]{}()$%!#~^\\]+$"#,
        options: .regularExpression) != nil
    // Long relative paths are not secrets: judge each path segment on its own.
    if full, safe(command.replacingOccurrences(of: "/", with: " ")),
      !command.lowercased().contains("/users/"), !command.lowercased().contains("/home/")
    { return command }
    guard let first = command.split(whereSeparator: { $0 == " " || $0 == "\n" }).first else {
      return nil
    }
    let executable = String(first.split(separator: "/").last ?? first)
    let name = short(executable, fallback: "")
    return name.isEmpty || name.contains("/") ? nil : name + " …"
  }

  private static func target(_ u: ToolUpdate, root: URL) -> String? {
    if let command = u.command { return displayCommand(command, root: root) }
    guard var path = u.path, path.utf8.count <= 4096 else { return nil }
    for prefix in roots(root) where path.hasPrefix(prefix + "/") {
      path.removeFirst(prefix.count + 1)
      break
    }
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

/// The command a login-shell launcher such as `/bin/zsh -lc '…'` runs, for approval previews.
public func shellCommand(_ command: String) -> String { ToolRecorder.unwrapShell(command) }
