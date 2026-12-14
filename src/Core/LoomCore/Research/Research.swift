import CryptoKit
import Darwin
import Foundation

// Research mode: the read-only research prompt, citations and source excerpts, and checking
// that every cited file range really exists before a report is saved.

func researchPrompt(_ question: String, hasProject: Bool) -> String {
  let evidence =
    hasProject
    ? """
    Read the relevant files. Cite evidence using Markdown links [path:lines](loom-src:relative/path#L1-L3).
    Include precise line numbers. External links must be HTTP(S). Acknowledge gaps.
    """
    : "There is no project. State the limits of your evidence. Include external URLs only when known."
  return """
    Answer the research question in its language. Work read-only. Return a Markdown report with
    conclusions, supporting evidence, sources and unresolved questions.
    \(evidence)

    \(question)
    """
}

public struct Citation: Codable, Identifiable {
  public let path: String
  public let firstLine, lastLine: Int
  public let verified: Bool
  public var id: String { "\(path)#L\(firstLine)-L\(lastLine)" }
}
public struct SourceExcerpt: Codable {
  public let text: String
  public let changed: Bool
}
struct SourceRange: Hashable {
  let path: String
  let first, last: Int
  private static let expression = try! NSRegularExpression(
    pattern: #"loom-src:([^\s()<>#]+)#L([0-9]+)(?:-L?([0-9]+))?"#)

  static func parse(_ text: String, wholeLink: Bool = false) -> [SourceRange] {
    let str = text as NSString
    let full = NSRange(location: 0, length: str.length)
    var seen = Set<SourceRange>()
    var result = [SourceRange]()
    expression.enumerateMatches(in: text, range: full) { match, _, stop in
      guard let match, !wholeLink || match.range == full else { return }
      let encoded = str.substring(with: match.range(at: 1))
      let first = Int(str.substring(with: match.range(at: 2))) ?? 0
      let last =
        match.range(at: 3).location == NSNotFound
        ? first : (Int(str.substring(with: match.range(at: 3))) ?? 0)
      let ref = SourceRange(
        path: encoded.removingPercentEncoding ?? encoded, first: first, last: last)
      if seen.insert(ref).inserted { result.append(ref) }
      if result.count == 128 { stop.pointee = true }
    }
    return result
  }
  func excerpt(in lines: [String]) throws -> SourceExcerptData {
    guard first > 0, last >= first, last - first < 500, last <= lines.count else {
      throw LoomError("Invalid or missing source lines")
    }
    let text = lines[(first - 1)..<last].joined(separator: "\n")
    return SourceExcerptData(
      text: text,
      digest: SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined())
  }
}
struct SourceExcerptData { let text, digest: String }
struct CheckedReference {
  let range: SourceRange
  let digest: String?
}

extension Citation {
  public func matches(_ url: URL) -> Bool {
    guard url.scheme == "loom-src" else { return false }
    var link = url.absoluteString
    // Some Foundation versions encode the fragment separator of an opaque URL.
    // Restore only the final line marker; encoded characters in the path remain intact.
    if !link.contains("#"), let marker = link.range(of: "%23L", options: .backwards) {
      link.replaceSubrange(marker, with: "#L")
    }
    return SourceRange.parse(link, wholeLink: true).first
      == SourceRange(path: path, first: firstLine, last: lastLine)
  }
}

extension Store {
  func checkReferences(answer: String, conversation: Conversation) -> [CheckedReference] {
    guard conversation.project != nil else { return [] }
    let root = try? directory(conversation)
    let ranges = SourceRange.parse(answer)
    var digests = [SourceRange: String]()
    for (path, references) in Dictionary(grouping: ranges, by: \.path) {
      guard let root, let lines = try? sourceLines(root, path: path) else { continue }
      for ref in references { digests[ref] = try? ref.excerpt(in: lines).digest }
    }
    return ranges.map { CheckedReference(range: $0, digest: digests[$0]) }
  }

  func saveReferences(_ references: [CheckedReference], for run: String) throws {
    for ref in references {
      try rows(
        "INSERT OR IGNORE INTO citations VALUES(?,?,?,?,?)",
        [run, ref.range.path, String(ref.range.first), String(ref.range.last), ref.digest])
    }
  }
  public func citations(_ turn: String) throws -> [Citation] {
    try rows(
      "SELECT path, CAST(firstLine AS INTEGER), CAST(lastLine AS INTEGER), MAX(digest) FROM citations WHERE turn=? GROUP BY path, CAST(firstLine AS INTEGER), CAST(lastLine AS INTEGER) ORDER BY MIN(rowid)",
      [turn]
    ).map {
      Citation(
        path: $0[0]!, firstLine: Int($0[1]!) ?? 0, lastLine: Int($0[2]!) ?? 0,
        verified: $0[3] != nil)
    }
  }
  public func source(_ turn: String, citation: Citation) throws -> SourceExcerpt {
    guard
      let r = try rows(
        """
        SELECT t.conversation,c.digest FROM citations c JOIN turns t ON t.id=c.turn
        WHERE c.turn=? AND c.path=? AND ltrim(c.firstLine,'0')=? AND ltrim(c.lastLine,'0')=? AND c.digest IS NOT NULL
        ORDER BY c.rowid LIMIT 1
        """, [turn, citation.path, String(citation.firstLine), String(citation.lastLine)]
      ).first,
      let digest = r[1]
    else { throw LoomError("Unverified source reference") }
    let c = try conversation(r[0]!)
    guard c.project != nil else { throw LoomError("Project unavailable") }
    let range = SourceRange(path: citation.path, first: citation.firstLine, last: citation.lastLine)
    let current = try range.excerpt(in: sourceLines(directory(c), path: citation.path))
    return SourceExcerpt(text: current.text, changed: current.digest != digest)
  }
}

// Resolve each component relative to an open directory. A symlink swapped in during a read cannot escape the project.
private func sourceLines(_ root: URL, path: String) throws -> [String] {
  let parts = path.components(separatedBy: "/")
  guard !path.contains("\0"), path.utf8.count <= 4096,
    parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." })
  else { throw LoomError("Invalid source range or path") }
  var fd = open(root.path, O_DIRECTORY | O_NOFOLLOW | O_RDONLY | O_CLOEXEC)
  guard fd >= 0 else { throw LoomError("Project unavailable") }
  defer { close(fd) }
  for (i, part) in parts.enumerated() {
    let flags = O_NOFOLLOW | O_RDONLY | O_CLOEXEC | O_NONBLOCK
    let next = openat(fd, part, i < parts.count - 1 ? flags | O_DIRECTORY : flags)
    guard next >= 0 else { throw LoomError("Source missing or outside project") }
    close(fd)
    fd = next
  }
  var info = stat()
  let limit = 4 * 1024 * 1024
  guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size <= limit else {
    throw LoomError("Unsupported source file")
  }
  let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
  let data = try handle.read(upToCount: limit + 1) ?? Data()
  guard data.count <= limit, let text = String(data: data, encoding: .utf8) else {
    throw LoomError("Unsupported source encoding or size")
  }
  var lines = text.components(separatedBy: "\n")
  if lines.last == "" { lines.removeLast() }
  return lines
}
