import Foundation

/// Turns a run's events into the short lines a terminal shows beside the answer: one per tool,
/// naming the file or command, and a second one only when the result says more.
public struct RunEventLines {
  private var shown = [Int: String]()

  /// One word per kind of tool, whichever agent ran it.
  private static let verbs = [
    "commandExecution": "run", "fileChange": "edit", "listFiles": "list", "webSearch": "web",
    "mcpToolCall": "mcp", "Bash": "run", "Read": "read", "Edit": "edit", "MultiEdit": "edit",
    "Write": "write", "Glob": "list", "Grep": "search", "WebSearch": "web", "WebFetch": "fetch",
  ]

  public init() {}

  /// Nil when the event adds nothing the reader has not seen.
  public mutating func line(_ event: RunEvent) -> String? {
    guard ["toolStarted", "toolUpdated", "toolFinished"].contains(event.type), let tool = event.tool
    else { return "[\(event.type)] \(event.value)" }
    let started = "[\(Self.verbs[tool.name] ?? tool.name)]" + (tool.target.map { " " + $0 } ?? "")
    if event.type != "toolFinished" {
      // Some agents name the target only after the first event.
      if shown[tool.id] == started || (shown[tool.id] != nil && tool.target == nil) { return nil }
      shown[tool.id] = started
      return started
    }
    var result = [String]()
    if tool.state == .failed { result.append("failed" + (tool.exitCode.map { " (exit \($0))" } ?? "")) }
    if let changes = tool.changes { result.append(changes) }
    if let output = tool.output { result.append(output.replacingOccurrences(of: "\n", with: " · ")) }
    let known = shown.removeValue(forKey: tool.id)
    if known != nil, result.isEmpty, tool.target == nil || known == started { return nil }
    // A result names its tool again: others may have started in between.
    let subject = tool.target == nil ? known ?? started : started
    return result.isEmpty ? subject : subject + " → " + result.joined(separator: " · ")
  }
}
