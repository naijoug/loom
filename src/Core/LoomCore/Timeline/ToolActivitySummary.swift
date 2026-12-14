import Foundation

/// Display summary for one turn's legacy tool labels. Event types are absent from Turn.tools.
public struct ToolActivitySummary {
  public let entries: [String]
  /// Nil if any activity lacks a reliable call ID.
  public let count: Int?

  public init(_ snapshot: TurnSnapshot) {
    if snapshot.legacy { self.init(snapshot.turn.tools); return }
    let calls = snapshot.tools
    self.init(entries: calls.map { $0.name }, count: calls.allSatisfy(\.identified) ? calls.count : nil)
  }

  private init(entries: [String], count: Int?) {
    self.entries = entries
    self.count = count
  }

  public init(_ labels: [String]) {
    var entries: [String] = []
    var positions: [String: Int] = [:]
    var canCount = true

    for label in labels {
      guard let (name, id) = Self.parse(label) else {
        entries.append(label)
        canCount = false
        continue
      }

      if let index = positions[id] {
        // ACP can refine its title. Claude's result carries no tool name.
        if name != "tool result" && name != "tool" { entries[index] = label }
      } else {
        positions[id] = entries.count
        entries.append(label)
      }
    }
    self.entries = entries
    count = canCount ? entries.count : nil
  }

  private static func parse(_ label: String) -> (name: String, id: String)? {
    // Service caps labels at 256 characters and ACP caps IDs at 160 Unicode scalars.
    // Neither marks truncation, so even an exact fit could be a shared prefix.
    guard label.count < 256 else { return nil }
    let parts = label.components(separatedBy: " · ")
    guard parts.count == 2, !parts[0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    let id = parts[1]
    guard !id.isEmpty, id.unicodeScalars.count < 160,
      id.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
      id.rangeOfCharacter(from: .controlCharacters) == nil,
      !id.hasSuffix("…"), !id.hasSuffix("...")
    else { return nil }
    return (parts[0], id)
  }
}
