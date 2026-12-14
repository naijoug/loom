import Foundation

/// Pure Markdown block parser shared by UI and tests.
public enum MarkdownParser {
  public static func parse(_ text: String) -> [MarkdownBlock] {
    let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\t", with: "    ")
      .components(separatedBy: "\n")
    var blocks = [MarkdownBlock]()
    var paragraph = [String]()
    var items = [MarkdownListItem]()
    var blankInList = false
    var i = 0

    func flushParagraph() {
      if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
      paragraph = []
    }
    func flushList() {
      if !items.isEmpty { blocks.append(.list(items)) }
      items = []
      blankInList = false
    }
    func flush() {
      flushParagraph()
      flushList()
    }

    while i < lines.count {
      let line = lines[i]
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      let indent = line.prefix(while: { $0 == " " }).count

      // Fenced code (``` or ~~~); an unclosed fence runs to the end while streaming.
      if let fence = fence(trimmed) {
        flush()
        let language = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
        var code = [String]()
        i += 1
        while i < lines.count {
          let candidate = lines[i].trimmingCharacters(in: .whitespaces)
          if candidate.hasPrefix(fence) && candidate.allSatisfy({ $0 == fence.first }) { break }
          let own = lines[i].prefix(while: { $0 == " " }).count
          code.append(String(lines[i].dropFirst(min(indent, own))))
          i += 1
        }
        blocks.append(.code(language: language.lowercased(), code: code.joined(separator: "\n")))
        i += 1
        continue
      }

      if trimmed.isEmpty {
        flushParagraph()
        if !items.isEmpty { blankInList = true }
        i += 1
        continue
      }

      // List items and their continuation lines.
      if let item = listItem(line) {
        flushParagraph()
        // A blank line followed by a different kind of top-level item starts a new list.
        if blankInList, let last = items.last, item.depth == 0, last.marker.kind != item.marker.kind {
          flushList()
        }
        items.append(item)
        blankInList = false
        i += 1
        continue
      }
      if !items.isEmpty {
        if indent >= 2 || !blankInList {
          items[items.count - 1].text += (blankInList ? "\n" : " ") + trimmed
          blankInList = false
          i += 1
          continue
        }
        flushList()
      }

      // Headings.
      let hashes = trimmed.prefix(while: { $0 == "#" }).count
      if (1...6).contains(hashes)
        && (trimmed.count == hashes || trimmed.dropFirst(hashes).hasPrefix(" "))
      {
        flush()
        let title = trimmed.dropFirst(hashes).trimmingCharacters(in: CharacterSet(charactersIn: " #"))
        blocks.append(.heading(hashes, title))
        i += 1
        continue
      }

      // Horizontal rule.
      if isRule(trimmed) {
        flush()
        blocks.append(.rule)
        i += 1
        continue
      }

      // Quotes and callouts.
      if trimmed.hasPrefix(">") {
        flush()
        var inner = [String]()
        while i < lines.count {
          let q = lines[i].trimmingCharacters(in: .whitespaces)
          guard q.hasPrefix(">") else { break }
          var rest = q.dropFirst()
          if rest.hasPrefix(" ") { rest = rest.dropFirst() }
          inner.append(String(rest))
          i += 1
        }
        if let first = inner.first, let (kind, title) = callout(first) {
          blocks.append(.callout(kind, title, parse(inner.dropFirst().joined(separator: "\n"))))
        } else {
          blocks.append(.quote(parse(inner.joined(separator: "\n"))))
        }
        continue
      }

      // Tables: a pipe row followed by a separator row.
      if trimmed.contains("|"), i + 1 < lines.count,
        let alignments = separator(lines[i + 1].trimmingCharacters(in: .whitespaces))
      {
        let header = cells(trimmed)
        flush()
        var rows = [[String]]()
        i += 2
        while i < lines.count {
          let row = lines[i].trimmingCharacters(in: .whitespaces)
          guard !row.isEmpty, row.contains("|") else { break }
          var values = cells(row)
          if values.count < header.count {
            values += Array(repeating: "", count: header.count - values.count)
          }
          rows.append(Array(values.prefix(header.count)))
          i += 1
        }
        let fitted = (0..<header.count).map { $0 < alignments.count ? alignments[$0] : .leading }
        blocks.append(.table(header: header, alignments: fitted, rows: rows))
        continue
      }

      paragraph.append(trimmed)
      i += 1
    }
    flush()
    return blocks
  }

  private static func fence(_ trimmed: String) -> String? {
    for marker in ["```", "~~~"] where trimmed.hasPrefix(marker) {
      return String(trimmed.prefix(while: { $0 == marker.first }))
    }
    return nil
  }

  private static func listItem(_ line: String) -> MarkdownListItem? {
    let indent = line.prefix(while: { $0 == " " }).count
    let rest = line.dropFirst(indent)
    var marker: MarkdownListItem.Marker
    var body: Substring
    if let first = rest.first, "-*+".contains(first), rest.dropFirst().hasPrefix(" ") {
      if isRule(String(rest)) { return nil }
      marker = .bullet
      body = rest.dropFirst(2)
    } else {
      let digits = rest.prefix(while: \.isNumber)
      guard !digits.isEmpty, digits.count <= 9 else { return nil }
      let after = rest.dropFirst(digits.count)
      guard let dot = after.first, ".)".contains(dot), after.dropFirst().hasPrefix(" ") else {
        return nil
      }
      marker = .number(Int(digits) ?? 1)
      body = after.dropFirst(2)
    }
    body = body.drop(while: { $0 == " " })
    if case .bullet = marker {
      let lower = body.lowercased()
      if lower.hasPrefix("[ ] ") || lower == "[ ]" {
        marker = .task(false)
        body = body.dropFirst(3).drop(while: { $0 == " " })
      } else if lower.hasPrefix("[x] ") || lower == "[x]" {
        marker = .task(true)
        body = body.dropFirst(3).drop(while: { $0 == " " })
      }
    }
    return MarkdownListItem(depth: indent / 2, marker: marker, text: String(body))
  }

  private static func isRule(_ trimmed: String) -> Bool {
    let compact = trimmed.replacingOccurrences(of: " ", with: "")
    guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else { return false }
    return compact.allSatisfy { $0 == first }
  }

  private static func callout(_ line: String) -> (MarkdownCallout, String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.hasPrefix("[!"), let close = trimmed.firstIndex(of: "]") else { return nil }
    let name = trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2)..<close].lowercased()
    guard let kind = MarkdownCallout(rawValue: name) else { return nil }
    let title = trimmed[trimmed.index(after: close)...].trimmingCharacters(in: .whitespaces)
    return (kind, title.isEmpty ? kind.title : title)
  }

  private static func separator(_ line: String) -> [MarkdownAlignment]? {
    guard line.contains("-") else { return nil }
    let parts = cells(line)
    guard !parts.isEmpty else { return nil }
    var result = [MarkdownAlignment]()
    for part in parts {
      let p = part.replacingOccurrences(of: " ", with: "")
      guard !p.isEmpty, p.allSatisfy({ $0 == "-" || $0 == ":" }), p.contains("-") else { return nil }
      let left = p.hasPrefix(":")
      let right = p.hasSuffix(":")
      result.append(left && right ? .center : right ? .trailing : .leading)
    }
    return result
  }

  private static func cells(_ line: String) -> [String] {
    var row = line.trimmingCharacters(in: .whitespaces)
    if row.hasPrefix("|") { row.removeFirst() }
    if row.hasSuffix("|") && !row.hasSuffix("\\|") { row.removeLast() }
    var cells = [String]()
    var current = ""
    var escaped = false
    var inCode = false
    for ch in row {
      if escaped {
        current.append(ch)
        escaped = false
      } else if ch == "\\" {
        escaped = true
      } else if ch == "`" {
        inCode.toggle()
        current.append(ch)
      } else if ch == "|" && !inCode {
        cells.append(current.trimmingCharacters(in: .whitespaces))
        current = ""
      } else {
        current.append(ch)
      }
    }
    cells.append(current.trimmingCharacters(in: .whitespaces))
    return cells
  }
}
