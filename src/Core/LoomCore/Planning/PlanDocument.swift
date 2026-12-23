import Foundation

// A project's plan documents: Markdown under its plan folders, read in place. Checkboxes in them
// count as progress and can become tasks.

public struct PlanDocument: Codable, Equatable, Identifiable, Sendable {
  public var id: String { path }
  /// Relative to the project.
  public let path: String
  public let title: String
  /// Checkboxes in the document.
  public let done, total: Int
  /// Seconds since 1970.
  public let modified: Double

  /// The unticked checkboxes, without their inline marks.
  public static func openItems(_ text: String) -> [String] {
    boxes(text).filter { !$0.done }.map { MarkdownOutline.plain($0.text) }
  }

  static func boxes(_ text: String) -> [(text: String, done: Bool)] {
    var fenced = false
    return text.components(separatedBy: "\n").compactMap { raw in
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.hasPrefix("```") { fenced.toggle() }
      guard !fenced, let mark = line.range(of: #"^([-*+]|\d+[.)]) \[[ xX]\] +"#, options: .regularExpression)
      else { return nil }
      let text = String(line[mark.upperBound...])
      return text.isEmpty ? nil : (text, !line[mark].contains("[ ]"))
    }
  }

  static func title(_ text: String) -> String? {
    text.components(separatedBy: "\n").prefix(40).first { $0.hasPrefix("# ") }
      .map { MarkdownOutline.plain(String($0.dropFirst(2)).trimmingCharacters(in: .whitespaces)) }
  }
}

extension Store {
  private static let planFolders = ["docs/plans", "docs/plan", "plans", "plan"]
  private static let planFiles = ["TODO.md", "ROADMAP.md", "PLAN.md", "docs/TODO.md", "docs/ROADMAP.md"]

  /// Newest path first, so folders named by date read like a journal and the index leads.
  public func planDocuments(_ project: String) throws -> [PlanDocument] {
    let root = try projectDirectory(project)
    let paths = Self.planFiles + ProjectFiles.find(suffix: ".md", in: Self.planFolders, of: root).reversed()
    var seen = Set<String>()
    return paths.compactMap { path in
      // One file under two spellings on a case-insensitive disk is still one document.
      guard seen.insert(path.lowercased()).inserted, let text = try? ProjectFiles.text(root, path: path)
      else { return nil }
      let file = root.appendingPathComponent(path)
      let boxes = PlanDocument.boxes(text)
      let modified = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
      return PlanDocument(
        path: path, title: PlanDocument.title(text) ?? file.deletingPathExtension().lastPathComponent,
        done: boxes.filter(\.done).count, total: boxes.count, modified: modified?.timeIntervalSince1970 ?? 0)
    }
  }

  /// Any Markdown file in the project: plans link to each other and to other documents.
  public func planDocument(_ project: String, path: String) throws -> String {
    guard path.lowercased().hasSuffix(".md") else { throw LoomError("只能打开 Markdown 文件。") }
    return try ProjectFiles.text(projectDirectory(project), path: path)
  }
}
