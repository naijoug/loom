import Foundation

/// A workspace-scoped file candidate for Composer `@` file references.
public struct ProjectFileCandidate: Equatable, Hashable, Identifiable, Sendable {
  public var id: String { relativePath }
  public let relativePath: String
  public let fileName: String
  public let directory: String

  public init(relativePath: String) {
    self.relativePath = relativePath
    let parts = relativePath.split(separator: "/", omittingEmptySubsequences: false)
    if parts.count <= 1 {
      self.fileName = relativePath
      self.directory = ""
    } else {
      self.fileName = String(parts.last ?? "")
      self.directory = parts.dropLast().joined(separator: "/")
    }
  }
}

/// Active `@query` token detected in a draft string.
public struct FileReferenceQuery: Equatable, Sendable {
  /// The query text following `@` (empty when the user just typed `@`).
  public let query: String
  /// Full range including the leading `@` up to the cursor.
  public let tokenRange: Range<String.Index>

  public init(query: String, tokenRange: Range<String.Index>) {
    self.query = query
    self.tokenRange = tokenRange
  }

  /// Detects an active `@file` token ending at `cursor` (defaults to end of `draft`).
  /// Ignores email-like tokens (`foo@bar.com`) and path traversal (`..` or leading `/`).
  public static func detect(in draft: String, cursor: String.Index? = nil) -> Self? {
    let end = cursor ?? draft.endIndex
    guard end <= draft.endIndex, end > draft.startIndex else { return nil }
    var idx = end
    while idx > draft.startIndex {
      let prev = draft.index(before: idx)
      let ch = draft[prev]
      if ch.isWhitespace || ch.isNewline {
        return nil
      }
      if ch == "@" {
        // Require `@` to start the draft or follow whitespace / opening delimiter so emails don't trigger.
        if prev > draft.startIndex {
          let beforeAt = draft[draft.index(before: prev)]
          let allowedBoundary =
            beforeAt.isWhitespace || beforeAt.isNewline
            || "([{\"'`".contains(beforeAt)
          guard allowedBoundary else { return nil }
        }
        let queryStart = draft.index(after: prev)
        let query = String(draft[queryStart..<end])
        if query.hasPrefix("/") || query.contains("..") || query.contains("\0") {
          return nil
        }
        return FileReferenceQuery(query: query, tokenRange: prev..<end)
      }
      idx = prev
    }
    return nil
  }
}

/// Safe, bounded workspace file index for `@` file reference autocomplete and insertion.
public struct ProjectFileIndex: Equatable, Sendable {
  public static let defaultIgnoredDirectories: Set<String> = [
    ".git", "node_modules", ".build", ".swiftpm", "DerivedData", "__pycache__", ".venv", ".next",
  ]
  public static let defaultMaxIndexedFiles = 5_000
  public static let defaultMaxDepth = 12
  public static let defaultCandidateLimit = 12

  public let rootPath: String
  public let files: [String]
  public let truncated: Bool

  public init(rootPath: String, files: [String], truncated: Bool = false) {
    self.rootPath = rootPath
    self.files = files
    self.truncated = truncated
  }

  /// Scans `root` safely within workspace boundaries, skipping symlinks and ignored directories.
  public static func scan(
    root: URL,
    ignoredDirectories: Set<String> = defaultIgnoredDirectories,
    maxFiles: Int = defaultMaxIndexedFiles,
    maxDepth: Int = defaultMaxDepth
  ) -> Self {
    let canonicalRoot = root.standardizedFileURL.resolvingSymlinksInPath()
    let fm = FileManager.default
    var isDir: ObjCBool = false
    guard fm.fileExists(atPath: canonicalRoot.path, isDirectory: &isDir), isDir.boolValue else {
      return Self(rootPath: canonicalRoot.path, files: [], truncated: false)
    }

    let rootPrefix = canonicalRoot.path.hasSuffix("/") ? canonicalRoot.path : canonicalRoot.path + "/"
    var results = [String]()
    var truncated = false
    let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey]

    func walk(_ dir: URL, depth: Int) {
      guard !truncated, depth <= maxDepth else { return }
      guard
        let children = try? fm.contentsOfDirectory(
          at: dir, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants])
      else { return }

      let sorted = children.sorted {
        $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
      }

      for child in sorted {
        guard !truncated else { return }
        let name = child.lastPathComponent
        if name == ".DS_Store" { continue }
        guard let values = try? child.resourceValues(forKeys: Set(keys)) else { continue }

        // Never follow symlinks: prevents workspace escape and directory cycles.
        if values.isSymbolicLink == true { continue }

        let resolved = child.standardizedFileURL.resolvingSymlinksInPath().path
        guard resolved.hasPrefix(rootPrefix) else { continue }
        let relative = String(resolved.dropFirst(rootPrefix.count))
        guard !relative.isEmpty, !relative.contains("..") else { continue }

        if values.isDirectory == true {
          if ignoredDirectories.contains(name) { continue }
          walk(child, depth: depth + 1)
        } else if values.isRegularFile == true {
          if results.count >= maxFiles {
            truncated = true
            return
          }
          results.append(relative)
        }
      }
    }

    walk(canonicalRoot, depth: 0)
    return Self(rootPath: canonicalRoot.path, files: results, truncated: truncated)
  }

  /// Filters and ranks project files against a `@` query, bounded by `limit`.
  public func filter(query: String, limit: Int = defaultCandidateLimit) -> [ProjectFileCandidate] {
    let cap = max(1, min(limit, 50))
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else {
      let shallowFirst = files.sorted { lhs, rhs in
        let ld = lhs.filter { $0 == "/" }.count
        let rd = rhs.filter { $0 == "/" }.count
        if ld != rd { return ld < rd }
        return lhs.localizedStandardCompare(rhs) == .orderedAscending
      }
      return shallowFirst.prefix(cap).map(ProjectFileCandidate.init(relativePath:))
    }

    var scored = [(score: Int, depth: Int, path: String)]()
    scored.reserveCapacity(min(files.count, cap * 4))

    for path in files {
      guard let score = Self.matchScore(query: q, path: path) else { continue }
      let depth = path.filter { $0 == "/" }.count
      scored.append((score, depth, path))
    }

    scored.sort { lhs, rhs in
      if lhs.score != rhs.score { return lhs.score < rhs.score }
      if lhs.depth != rhs.depth { return lhs.depth < rhs.depth }
      if lhs.path.count != rhs.path.count { return lhs.path.count < rhs.path.count }
      return lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
    }

    return scored.prefix(cap).map { ProjectFileCandidate(relativePath: $0.path) }
  }

  /// Replaces the detected `@query` token in `draft` with `@<relativePath> ` (quoting if needed).
  public static func insert(
    _ relativePath: String, into draft: String, replacing query: FileReferenceQuery
  ) -> String {
    let formatted: String
    if relativePath.contains(where: { $0.isWhitespace }) {
      formatted = "@\"\(relativePath)\" "
    } else {
      formatted = "@\(relativePath) "
    }
    var updated = draft
    updated.replaceSubrange(query.tokenRange, with: formatted)
    return updated
  }

  private static func matchScore(query: String, path: String) -> Int? {
    let lowerPath = path.lowercased()
    let fileName = (path.split(separator: "/").last.map(String.init) ?? path).lowercased()
    if fileName == query { return 0 }
    if fileName.hasPrefix(query) { return 1 }
    if lowerPath.hasPrefix(query) { return 2 }
    if fileName.contains(query) { return 3 }
    if lowerPath.contains(query) { return 4 }
    if isSubsequence(query, of: lowerPath) { return 5 }
    return nil
  }

  private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
    var ni = needle.startIndex
    var hi = haystack.startIndex
    while ni < needle.endIndex && hi < haystack.endIndex {
      if needle[ni] == haystack[hi] {
        ni = needle.index(after: ni)
      }
      hi = haystack.index(after: hi)
    }
    return ni == needle.endIndex
  }
}
