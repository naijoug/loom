import LoomCore
import SwiftUI

/// Unified diff with added and removed lines tinted. Long lines wrap, so a reviewer never
/// has to scroll sideways to read what an agent is about to write.
struct DiffView: View {
  let patch: String
  var maxLines = 2000

  private var lines: [String] {
    var all = patch.components(separatedBy: "\n")
    if all.last == "" { all.removeLast() }
    // File headers before the first hunk repeat the path the caller already shows.
    guard all.first?.hasPrefix("diff --git") == true,
      let hunk = all.firstIndex(where: { $0.hasPrefix("@@") })
    else { return all }
    return Array(all[hunk...])
  }

  var body: some View {
    let all = lines
    let shown = all.prefix(maxLines)
    LazyVStack(alignment: .leading, spacing: 0) {
      ForEach(Array(shown.enumerated()), id: \.offset) { _, line in
        let style = CodeBlock.DiffLine(line)
        Text(line.isEmpty ? " " : line)
          .font(Typo.monoSmall)
          .foregroundStyle(style == .hunk ? Palette.text3 : style.foreground)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 10)
          .padding(.vertical, 1)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(style == .hunk ? Palette.hover.opacity(0.5) : style.background)
      }
      if all.count > shown.count {
        Text("还有 \(all.count - shown.count) 行未显示")
          .font(Typo.caption).foregroundStyle(Palette.text3)
          .padding(10)
      }
    }
    .padding(.vertical, 4)
  }

  /// A unified-style diff of two snippets: the changed middle, with up to two lines of context.
  /// Snippets carry no file line numbers, so there is no hunk header.
  static func patch(old: String, new: String) -> String {
    let a = old.components(separatedBy: "\n")
    let b = new.components(separatedBy: "\n")
    var head = 0
    while head < a.count, head < b.count, a[head] == b[head] { head += 1 }
    var tail = 0
    while tail < a.count - head, tail < b.count - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] {
      tail += 1
    }
    let context = 2
    var lines = [String]()
    let start = max(0, head - context)
    if old.isEmpty {
      // The newline that ends a file is not a line of its own.
      return (b.count > 1 && b.last == "" ? b.dropLast() : b[...]).map { "+" + $0 }.joined(separator: "\n")
    }
    lines += a[start..<head].map { " " + $0 }
    lines += a[head..<(a.count - tail)].map { "-" + $0 }
    lines += b[head..<(b.count - tail)].map { "+" + $0 }
    lines += a[(a.count - tail)..<min(a.count, a.count - tail + context)].map { " " + $0 }
    return lines.joined(separator: "\n")
  }
}
