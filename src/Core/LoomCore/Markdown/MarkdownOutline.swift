import Foundation

// A report's sections and the web pages it cites, for a contents list and a source list.

public struct MarkdownHeading: Equatable, Sendable, Identifiable {
  /// Position among the document's blocks.
  public let id: Int
  public let level: Int
  public let text: String
  /// The fragment other Markdown uses to link here, as GitHub writes it.
  public let slug: String
}

public struct MarkdownWebLink: Equatable, Sendable, Identifiable {
  public var id: String { url.absoluteString }
  public let title: String
  public let url: URL
}

public enum MarkdownOutline {
  public static func headings(_ blocks: [MarkdownBlock]) -> [MarkdownHeading] {
    var used = [String: Int]()
    return blocks.enumerated().compactMap { index, block in
      guard case .heading(let level, let value) = block else { return nil }
      let text = plain(value)
      let base = slug(text)
      let count = used[base, default: 0]
      used[base] = count + 1
      return MarkdownHeading(id: index, level: level, text: text, slug: count == 0 ? base : "\(base)-\(count)")
    }
  }

  /// Every web page linked from the text, once each, in reading order. Code is left out.
  public static func webLinks(_ text: String) -> [MarkdownWebLink] {
    var fenced = false
    let prose = text.components(separatedBy: "\n").filter { line in
      let fence = line.drop { $0 == " " }.hasPrefix("```")
      if fence { fenced.toggle() }
      return !fence && !fenced
    }.joined(separator: "\n")
    guard let link = try? NSRegularExpression(
      pattern: #"\[((?:[^\[\]]|\[[^\]]*\])+)\]\(<?(https?://[^\s<>()]+(?:\([^\s()]*\)[^\s<>()]*)*)>?(?:\s+"[^"]*")?\)|(https?://[^\s<>()\[\]`"，。；、）」]+)"#)
    else { return [] }
    let whole = prose as NSString
    var seen = Set<String>(), result = [MarkdownWebLink]()
    for match in link.matches(in: prose, range: NSRange(location: 0, length: whole.length)) {
      func part(_ index: Int) -> String? {
        let range = match.range(at: index)
        return range.location == NSNotFound ? nil : whole.substring(with: range)
      }
      let bare = part(3).map { String($0.reversed().drop { ".,;:!?".contains($0) }.reversed()) }
      guard let address = part(2) ?? bare, let url = URL(string: address), let host = url.host(),
        seen.insert(address).inserted else { continue }
      let title = part(1).map(plain) ?? ""
      result.append(MarkdownWebLink(title: title.isEmpty || title == address ? host + url.path() : title, url: url))
    }
    return result
  }

  /// Heading or link text without its inline marks.
  static func plain(_ value: String) -> String {
    let parsed = try? AttributedString(
      markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
    return parsed.map { String($0.characters) } ?? value
  }

  static func slug(_ text: String) -> String {
    String(
      text.lowercased().unicodeScalars.compactMap { scalar -> Character? in
        if scalar == " " { return "-" }
        return scalar == "-" || scalar == "_" || CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : nil
      })
  }
}
