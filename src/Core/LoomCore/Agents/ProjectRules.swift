import Foundation

/// The instructions a project keeps for coding agents, for engines that do not read the file
/// themselves the way Loom runs them (Loom Agent, and Claude Code in safe mode).
enum ProjectRules {
  static let limit = 32_000

  /// The first of `names` in the project root that is a regular file inside it. A symbolic link
  /// is skipped: its target is usually the other name.
  static func load(_ directory: URL, preferring names: [String]) -> (name: String, text: String)? {
    for name in names {
      let url = directory.appendingPathComponent(name)
      guard LoomResources.isContainedRegularFile(url, within: directory),
        let data = try? Data(contentsOf: url), data.count <= 1 << 20
      else { continue }
      let text = String(decoding: data.prefix(limit), as: UTF8.self)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { continue }
      return (name, text + (data.count > limit ? "\n… (truncated; read \(name) for the rest)" : ""))
    }
    return nil
  }
}
