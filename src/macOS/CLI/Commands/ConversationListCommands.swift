import Foundation
import LoomCore

// `loom search` and `loom chat|research rename|pin|unpin|archive|unarchive|delete`: managing
// the conversation list without starting a turn.

extension CLI {
  func conversationListCommand() throws -> Int32? {
    if w[0] == "search" {
      guard w.count > 1 else { throw Usage(help) }
      let found = try db.search(w.dropFirst().joined(separator: " "))
      writeLine(
        machine
          ? try json(found)
          : found.isEmpty
            ? "No matches"
            : found.map {
              "\($0.conversation)  \($0.kind.rawValue)\($0.archived ? "  archived" : "")  \($0.title)\n    \($0.field.rawValue): \($0.snippet)"
            }.joined(separator: "\n"))
      return 0
    }
    guard let kind = Kind(rawValue: w[0]), w.count >= 3,
      ["rename", "pin", "unpin", "archive", "unarchive", "delete"].contains(w[1]),
      w[1] == "rename" ? w.count > 3 : w.count == 3
    else { return nil }
    let c = try db.conversation(w[2])
    guard c.kind == kind else { throw Usage("Conversation belongs to \(c.kind.rawValue)") }
    let changed: Conversation
    switch w[1] {
    case "rename": changed = try db.rename(c.id, title: w.dropFirst(3).joined(separator: " "))
    case "pin", "unpin": changed = try db.mark(c.id, pinned: w[1] == "pin")
    case "archive", "unarchive": changed = try db.mark(c.id, archived: w[1] == "archive")
    default:
      guard a.flags.contains("--yes") else {
        throw Usage("Deleting “\(c.title)” cannot be undone. Add --yes to delete it.")
      }
      try db.delete(conversation: c.id)
      writeLine(machine ? try json(["deleted": c.id]) : "Deleted \(c.id)")
      return 0
    }
    writeLine(machine ? try json(changed) : "\(changed.id)  \(changed.title)")
    return 0
  }
}
