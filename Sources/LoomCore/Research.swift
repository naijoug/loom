import CryptoKit
import Darwin
import Foundation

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
public struct SourceExcerpt {
  public let text: String
  public let changed: Bool
}
extension Store {
  func captureReferences(_ run: String, answer: String, conversation: Conversation) throws {
    guard conversation.project != nil else { return }
    let root = try? directory(conversation)
    let pattern = #"loom-src:([^\s()<>#]+)#L([0-9]+)(?:-L?([0-9]+))?"#
    let regex = try NSRegularExpression(pattern: pattern)
    let str = answer as NSString
    for match in regex.matches(in: answer, range: NSRange(location: 0, length: str.length)).prefix(
      128)
    {
      let raw = str.substring(with: match.range(at: 1))
      let path = raw.removingPercentEncoding ?? raw
      let start = str.substring(with: match.range(at: 2))
      let end =
        match.range(at: 3).location == NSNotFound ? start : str.substring(with: match.range(at: 3))
      let digest = root.flatMap {
        try? excerpt($0, path: path, first: Int(start) ?? 0, last: Int(end) ?? 0).digest
      }
      try rows(
        "INSERT OR IGNORE INTO citations VALUES(?,?,?,?,?)", [run, path, start, end, digest])
    }
  }
  public func citations(_ turn: String) throws -> [Citation] {
    try rows(
      "SELECT path,firstLine,lastLine,digest FROM citations WHERE turn=? ORDER BY rowid", [turn]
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
        WHERE c.turn=? AND c.path=? AND c.firstLine=? AND c.lastLine=?
        """, [turn, citation.path, String(citation.firstLine), String(citation.lastLine)]
      ).first,
      let digest = r[1]
    else { throw LoomError("Unverified source reference") }
    let c = try conversation(r[0]!)
    guard c.project != nil else { throw LoomError("Project unavailable") }
    let current = try excerpt(
      directory(c), path: citation.path, first: citation.firstLine, last: citation.lastLine)
    return SourceExcerpt(text: current.text, changed: current.digest != digest)
  }
}

// Resolve each component relative to an open directory. A symlink swapped in during a read cannot escape the project.
private func excerpt(_ root: URL, path: String, first: Int, last: Int) throws -> (
  text: String, digest: String
) {
  let parts = path.components(separatedBy: "/")
  guard !path.contains("\0"), path.utf8.count <= 4096, first > 0, last >= first, last - first < 500,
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
  guard last <= lines.count else { throw LoomError("Source line range no longer exists") }
  let excerpt = lines[(first - 1)..<last].joined(separator: "\n")
  return (
    excerpt, SHA256.hash(data: Data(excerpt.utf8)).map { String(format: "%02x", $0) }.joined()
  )
}
