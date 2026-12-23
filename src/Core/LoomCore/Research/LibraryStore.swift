import Foundation

// Where libraries come from: `*.library.json` files in the user's projects and the answers of
// Research conversations. Loom reads them in place and keeps no copy.

/// A library in the list, with where it was found.
public struct LibraryInfo: Codable, Equatable, Identifiable, Sendable {
  /// `file:<project>:<path>` or `turn:<turn>`.
  public let id: String
  public let title: String
  public let summary, updated: String?
  public let products, features: Int
  public var project, path, conversation: String?
  /// Why the file could not be read; the counts are then zero.
  public var problem: String?
}

extension LibraryInfo {
  public init(
    id: String, library: ResearchLibrary, project: String? = nil, path: String? = nil,
    conversation: String? = nil
  ) {
    self.init(
      id: id, title: library.title, summary: library.summary, updated: library.updated,
      products: library.others.count, features: library.features.count, project: project, path: path,
      conversation: conversation)
  }
}

extension Store {
  /// Every library Loom can find: project files first, then Research answers, newest first.
  public func libraries() throws -> [LibraryInfo] {
    var result = [LibraryInfo]()
    for project in try projects() where project.worktree == nil {
      let root = URL(fileURLWithPath: project.path)
      for path in ProjectFiles.find(suffix: ResearchLibrary.fileSuffix, in: ["", "docs", "research"], of: root) {
        let id = "file:\(project.id):\(path)"
        do {
          let library = try fileLibrary(root, path)
          result.append(LibraryInfo(id: id, library: library, project: project.id, path: path))
        } catch {
          result.append(
            LibraryInfo(
              id: id, title: String(path.split(separator: "/").last ?? ""), summary: nil, updated: nil,
              products: 0, features: 0, project: project.id, path: path,
              problem: error.localizedDescription))
        }
      }
    }
    // The last answer of each conversation that carries a library.
    let answers = try rows(
      """
      SELECT t.id,c.id,c.project,t.answer FROM turns t JOIN conversations c ON c.id=t.conversation
      WHERE c.kind='research' AND t.status='completed' AND instr(t.answer,?)>0
      ORDER BY t.rowid DESC LIMIT 200
      """, ["```" + ResearchLibrary.fence])
    var seen = Set<String>()
    for row in answers {
      guard let turn = row[0], let conversation = row[1], !seen.contains(conversation),
        let found = ResearchLibrary.extract(row[3] ?? "") else { continue }
      seen.insert(conversation)
      result.append(
        LibraryInfo(id: "turn:" + turn, library: found.library, project: row[2], conversation: conversation))
    }
    return result
  }

  public func library(_ id: String) throws -> ResearchLibrary {
    if let turn = id.removingPrefix("turn:") {
      guard let answer = try rows("SELECT answer FROM turns WHERE id=?", [turn]).first?[0],
        let found = ResearchLibrary.extract(answer) else { throw LoomError("没有找到这份资料库。") }
      return found.library
    }
    let file = try libraryFile(id)
    return try fileLibrary(file.root, file.path)
  }

  /// The Markdown note a library links to, as a path relative to the library file.
  public func libraryNote(_ id: String, path: String) throws -> String {
    let file = try libraryFile(id)
    var parts = file.path.split(separator: "/").dropLast().map(String.init)
    for part in path.split(separator: "/").map(String.init) {
      if part == ".." {
        guard !parts.isEmpty else { throw LoomError("笔记不在项目里。") }
        parts.removeLast()
      } else if part != "." {
        parts.append(part)
      }
    }
    guard parts.last?.hasSuffix(".md") == true else { throw LoomError("只能打开 Markdown 笔记。") }
    return try ProjectFiles.text(file.root, path: parts.joined(separator: "/"))
  }

  private func libraryFile(_ id: String) throws -> (root: URL, path: String) {
    let parts = id.split(separator: ":", maxSplits: 2).map(String.init)
    guard parts.count == 3, parts[0] == "file", parts[2].hasSuffix(ResearchLibrary.fileSuffix) else {
      throw LoomError("没有找到这份资料库。")
    }
    return (try projectDirectory(parts[1]), parts[2])
  }

  private func fileLibrary(_ root: URL, _ path: String) throws -> ResearchLibrary {
    try ResearchLibrary.parse(Data(ProjectFiles.text(root, path: path).utf8))
  }
}

extension String {
  func removingPrefix(_ prefix: String) -> String? {
    hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
  }
}
