import Foundation

/// A unified diff as numbered rows, and review comments on them written up as one message.

public struct DiffRow: Identifiable, Hashable, Sendable {
  public enum Kind: Sendable { case hunk, context, added, removed, note }
  public let id: Int
  public let kind: Kind
  /// Without the leading `+`, `-` or space.
  public let text: String
  /// Line numbers in the file before and after.
  public let old, new: Int?

  /// Parses one file's patch. Headers before the first hunk are dropped.
  public static func parse(_ patch: String) -> [DiffRow] {
    var rows = [DiffRow]()
    var old = 0, new = 0, inHunk = false
    var lines = patch.components(separatedBy: "\n")
    if lines.last == "" { lines.removeLast() }
    func add(_ kind: Kind, _ text: String, _ o: Int? = nil, _ n: Int? = nil) {
      rows.append(DiffRow(id: rows.count, kind: kind, text: text, old: o, new: n))
    }
    for line in lines {
      if line.hasPrefix("@@ "), let start = hunk(line) {
        (old, new) = start
        inHunk = true
        add(.hunk, line)
        continue
      }
      guard inHunk else { continue }
      let body = String(line.dropFirst())
      switch line.first {
      case "+":
        add(.added, body, nil, new)
        new += 1
      case "-":
        add(.removed, body, old, nil)
        old += 1
      case "\\": add(.note, String(body.drop { $0 == " " }))
      default:
        add(.context, body, old, new)
        old += 1
        new += 1
      }
    }
    return rows
  }

  /// First line on each side of "@@ -12,3 +14 @@".
  private static func hunk(_ line: String) -> (Int, Int)? {
    let parts = line.split(separator: " ")
    guard parts.count >= 3, parts[1].hasPrefix("-"), parts[2].hasPrefix("+"),
      let old = parts[1].dropFirst().split(separator: ",").first.flatMap({ Int($0) }),
      let new = parts[2].dropFirst().split(separator: ",").first.flatMap({ Int($0) })
    else { return nil }
    return (old, new)
  }
}

public struct ReviewComment: Identifiable, Equatable, Sendable {
  public let id = UUID()
  public let path: String
  public let row: DiffRow
  public var text: String
  public init(path: String, row: DiffRow, text: String) {
    self.path = path
    self.row = row
    self.text = text
  }

  /// One message for the agent: where each comment points, the line it is about, and the comment.
  public static func message(_ comments: [ReviewComment]) -> String {
    let ordered = comments.enumerated().sorted {
      ($0.element.path, $0.element.row.id, $0.offset) < ($1.element.path, $1.element.row.id, $1.offset)
    }.map(\.element)
    let items = ordered.enumerated().map { i, c in
      let place = c.row.new.map { "`\(c.path):\($0)`" }
        ?? "`\(c.path)`，已删除的原第 \(c.row.old ?? 0) 行"
      let quote = c.row.text.trimmingCharacters(in: .whitespaces).prefix(300)
      return "\(i + 1). \(place)\n" + (quote.isEmpty ? "" : "   > \(quote)\n")
        + c.text.split(separator: "\n", omittingEmptySubsequences: false)
        .map { "   " + $0 }.joined(separator: "\n")
    }
    return "请根据以下评审意见修改：\n\n" + items.joined(separator: "\n\n")
  }
}

extension Turn {
  /// Nonzero when Loom sent this turn itself to fix a failed check: which attempt in a row it is.
  public var fixRound: Int { ProjectCheckRules.round(of: request) }
}
