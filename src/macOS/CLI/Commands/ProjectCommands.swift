import Darwin
import Foundation
import LoomCore

// `loom project list` and `loom project add PATH`.

extension CLI {
  /// Registered project folders.
  func projectCommand() throws -> Int32? {
    if w == ["project", "list"] {
      let list = try db.projects()
      writeLine(
        machine ? try json(list) : list.map { "\($0.id)  \($0.path)" }.joined(separator: "\n"))
      return 0
    }
    if w.count == 3 && w.prefix(2) == ["project", "add"] {
      let p = try db.register(w[2], request: mutationID)
      writeLine(machine ? try json(p) : p.id)
      return 0
    }
    return nil
  }
}
