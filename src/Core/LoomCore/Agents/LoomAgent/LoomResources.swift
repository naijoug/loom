import Foundation

/// Skills and prompt templates for the Loom Agent, in pi's formats.
///
/// Locations (first name wins): project `.agents/skills` up to the repo root and `.loom/skills`,
/// Loom's managed `<profile>/skills`, then `~/.agents/skills`. Templates: project
/// `.loom/prompts`, then `<profile>/prompts`.
///
/// - A skill is a directory with `SKILL.md` (Agent Skills spec): frontmatter `name`, `description`,
///   optional `disable-model-invocation`. The system prompt lists name, description and path; the
///   model reads the file when a task matches. `/skill:name args` loads it explicitly.
/// - A prompt template is a Markdown file whose name is the command: `/review focus` expands
///   `$1`, `$@`, `$ARGUMENTS`, `${1:-default}`, `${@:-default}`, `${@:N}` and `${@:N:L}`.
public struct AgentResource: Codable, Equatable, Sendable, Identifiable {
  public enum Kind: String, Codable, Sendable { case skill, prompt }
  public let kind: Kind
  public let name: String
  public let description: String
  /// `SKILL.md` or the template file.
  public let path: String
  /// `loom` (managed by Loom), `user` (~/.agents/skills) or `project`.
  public let source: String
  /// Skills only: hidden from the model, still usable as `/skill:name`.
  public var manualOnly = false
  public var argumentHint: String? = nil
  /// For project-scoped resources, the canonical repo/project root boundary.
  public var boundary: String? = nil
  public var id: String { kind.rawValue + ":" + name }
}

enum LoomResources {
  static let nameRule = #"^[a-z0-9]+(-[a-z0-9]+)*\z"#
  static let limit = 200
  /// Tests point personal skill folders at a temporary home.
  nonisolated(unsafe) static var home = URL(fileURLWithPath: LaunchEnvironment.account.home)

  static func valid(_ name: String) -> Bool {
    name.count <= 64 && name.range(of: nameRule, options: .regularExpression) != nil
  }

  /// Directories searched in order; the first skill or template with a name wins.
  static func roots(_ kind: AgentResource.Kind, profile: URL, project: URL?) -> [(URL, String)] {
    var result = [(URL, String)]()
    if let project {
      // Project resources first so a project can override personal ones, as in pi.
      if kind == .skill {
        for dir in ancestors(of: project) {
          result.append((dir.appendingPathComponent(".agents/skills"), "project"))
        }
        result.append((project.appendingPathComponent(".loom/skills"), "project"))
      } else {
        result.append((project.appendingPathComponent(".loom/prompts"), "project"))
      }
    }
    result.append((managed(kind, profile: profile), "loom"))
    if kind == .skill {
      // pi's personal Agent Skills folder. Claude Code's ~/.claude/skills stay out by default;
      // `loom skill add` copies one in.
      result.append((home.appendingPathComponent(".agents/skills"), "user"))
    }
    return result
  }

  static func managed(_ kind: AgentResource.Kind, profile: URL) -> URL {
    profile.appendingPathComponent(kind == .skill ? "skills" : "prompts")
  }

  /// The project and its parents up to the repository root (or only itself outside a repo).
  static func ancestors(of project: URL) -> [URL] {
    var dirs = [URL]()
    var dir = project.standardizedFileURL
    for _ in 0..<12 {
      dirs.append(dir)
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent(".git").path) { return dirs }
      let parent = dir.deletingLastPathComponent()
      if parent.path == dir.path { break }
      dir = parent
    }
    return [project.standardizedFileURL]
  }

  /// Returns true only when `file` is not a symlink itself, resolves to a regular file, and stays
  /// strictly inside `boundaryRoot` after resolving all symlinks along both paths.
  static func isContainedRegularFile(_ file: URL, within boundaryRoot: URL) -> Bool {
    guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else {
      return false
    }
    let boundary = boundaryRoot.standardizedFileURL.resolvingSymlinksInPath().path
    let resolved = file.standardizedFileURL.resolvingSymlinksInPath().path
    guard resolved == boundary || resolved.hasPrefix(boundary + "/") else { return false }
    return (try? URL(fileURLWithPath: resolved).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
  }

  static func discover(_ kind: AgentResource.Kind, profile: URL, project: URL?) -> [AgentResource] {
    var found = [AgentResource]()
    var names = Set<String>()
    let projectBoundary = project.map { ancestors(of: $0).last ?? $0 }
    for (root, source) in roots(kind, profile: profile, project: project) {
      let files = kind == .skill ? skillFiles(in: root) : promptFiles(in: root)
      for file in files where found.count < limit {
        var target = file
        var boundaryPath: String? = nil
        if source == "project" {
          guard let projectBoundary, isContainedRegularFile(file, within: projectBoundary) else {
            continue
          }
          target = file.standardizedFileURL.resolvingSymlinksInPath()
          boundaryPath = projectBoundary.standardizedFileURL.resolvingSymlinksInPath().path
        }
        guard var r = load(kind, file: target, source: source), !names.contains(r.name) else { continue }
        r.boundary = boundaryPath
        names.insert(r.name)
        found.append(r)
      }
    }
    return found
  }

  /// `SKILL.md` files below `root`, at most four levels deep.
  static func skillFiles(in root: URL) -> [URL] {
    guard let walker = FileManager.default.enumerator(
      at: root, includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles, .skipsPackageDescendants])
    else { return [] }
    var files = [URL]()
    for case let url as URL in walker {
      if walker.level > 4 { walker.skipDescendants(); continue }
      if url.lastPathComponent == "SKILL.md" {
        files.append(url)
        walker.skipDescendants()
      }
      if ["node_modules", "scripts", "references", "assets"].contains(url.lastPathComponent) {
        walker.skipDescendants()
      }
    }
    return files.sorted { $0.path < $1.path }
  }

  static func promptFiles(in root: URL) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
      .filter { $0.pathExtension == "md" }.sorted { $0.path < $1.path }
  }

  static func load(_ kind: AgentResource.Kind, file: URL, source: String) -> AgentResource? {
    guard let data = try? Data(contentsOf: file), data.count <= 256_000 else { return nil }
    let (meta, body) = frontmatter(String(decoding: data, as: UTF8.self))
    if kind == .skill {
      let name = meta["name"] ?? file.deletingLastPathComponent().lastPathComponent
      guard valid(name), let description = meta["description"], !description.isEmpty else { return nil }
      return AgentResource(
        kind: .skill, name: name, description: String(description.prefix(1024)), path: file.path,
        source: source, manualOnly: meta["disable-model-invocation"] == "true")
    }
    let name = file.deletingPathExtension().lastPathComponent
    guard valid(name) else { return nil }
    let first = body.split(separator: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    let description = meta["description"] ?? first.map { String($0.prefix(120)) } ?? ""
    return AgentResource(
      kind: .prompt, name: name, description: description, path: file.path, source: source,
      argumentHint: meta["argument-hint"])
  }

  /// Flat `key: value` frontmatter; enough for the fields Loom reads.
  static func frontmatter(_ text: String) -> ([String: String], String) {
    let lines = text.components(separatedBy: "\n")
    guard lines.first?.trimmingCharacters(in: .whitespaces) == "---",
      let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" })
    else { return ([:], text) }
    var meta = [String: String]()
    for line in lines[1..<end] {
      guard let colon = line.firstIndex(of: ":"), !line.hasPrefix(" ") else { continue }
      let key = line[..<colon].trimmingCharacters(in: .whitespaces)
      var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      if value.count >= 2, let q = value.first, ["\"", "'"].contains(q), value.last == q {
        value = String(value.dropFirst().dropLast())
      }
      meta[key] = value
    }
    return (meta, lines[(end + 1)...].joined(separator: "\n"))
  }

  // MARK: Expansion

  /// Expand `/skill:name args` or `/template args`. Returns nil when the input is not a command
  /// Loom knows, so it reaches the model unchanged.
  static func expand(_ input: String, skills: [AgentResource], prompts: [AgentResource])
    -> (text: String, used: AgentResource)?
  {
    guard input.hasPrefix("/") else { return nil }
    let head = input.dropFirst().prefix { !$0.isWhitespace }
    let rest = input.dropFirst(head.count + 1).trimmingCharacters(in: .whitespacesAndNewlines)
    if head.hasPrefix("skill:") {
      let name = String(head.dropFirst(6))
      guard let skill = skills.first(where: { $0.name == name }) else { return nil }
      if skill.source == "project" {
        let fileURL = URL(fileURLWithPath: skill.path)
        let boundaryURL = URL(fileURLWithPath: skill.boundary ?? fileURL.deletingLastPathComponent().path)
        guard isContainedRegularFile(fileURL, within: boundaryURL) else { return nil }
      }
      guard let text = try? String(contentsOfFile: skill.path, encoding: .utf8)
      else { return nil }
      let dir = URL(fileURLWithPath: skill.path).deletingLastPathComponent().path
      var out = "<skill name=\"\(skill.name)\" location=\"\(dir)\">\n"
        + "References are relative to \(dir).\n\n" + frontmatter(text).1
        .trimmingCharacters(in: .whitespacesAndNewlines) + "\n</skill>"
      if !rest.isEmpty { out += "\n\n" + rest }
      return (out, skill)
    }
    guard let prompt = prompts.first(where: { $0.name == String(head) }) else { return nil }
    if prompt.source == "project" {
      let fileURL = URL(fileURLWithPath: prompt.path)
      let boundaryURL = URL(fileURLWithPath: prompt.boundary ?? fileURL.deletingLastPathComponent().path)
      guard isContainedRegularFile(fileURL, within: boundaryURL) else { return nil }
    }
    guard let text = try? String(contentsOfFile: prompt.path, encoding: .utf8)
    else { return nil }
    let body = frontmatter(text).1.trimmingCharacters(in: .whitespacesAndNewlines)
    return (substitute(body, arguments: shellWords(rest)), prompt)
  }

  /// pi's argument rules: whitespace splits; a quote opens only at the start of an argument;
  /// an unmatched quote stays text; `\"` inside quotes is a literal quote.
  static func shellWords(_ text: String) -> [String] {
    var words = [String]()
    let chars = Array(text)
    var i = 0
    while i < chars.count {
      while i < chars.count, chars[i].isWhitespace { i += 1 }
      guard i < chars.count else { break }
      if chars[i] == "\"" || chars[i] == "'" {
        let q = chars[i]
        var j = i + 1
        var word = ""
        var closed = false
        while j < chars.count {
          if chars[j] == "\\", j + 1 < chars.count, chars[j + 1] == q {
            word.append(q)
            j += 2
            continue
          }
          if chars[j] == q { closed = true; break }
          word.append(chars[j])
          j += 1
        }
        if closed {
          words.append(word)
          i = j + 1
          continue
        }
      }
      var word = ""
      while i < chars.count, !chars[i].isWhitespace {
        word.append(chars[i])
        i += 1
      }
      words.append(word)
    }
    return words
  }

  static func substitute(_ template: String, arguments: [String]) -> String {
    let all = arguments.joined(separator: " ")
    var out = template
    // ${@:N:L}, ${@:N}
    out = replace(out, #"\$\{@:(\d+)(?::(\d+))?\}"#) { groups in
      let start = max(1, Int(groups[1]) ?? 1) - 1
      guard start < arguments.count else { return "" }
      let slice = arguments[start...]
      let length = groups.count > 2 ? Int(groups[2]) : nil
      return (length.map { Array(slice.prefix($0)) } ?? Array(slice)).joined(separator: " ")
    }
    // ${N:-default}, ${@:-default}
    out = replace(out, #"\$\{(\d+|@):-([^}]*)\}"#) { groups in
      if groups[1] == "@" { return all.isEmpty ? groups[2] : all }
      let n = (Int(groups[1]) ?? 1) - 1
      return n >= 0 && n < arguments.count ? arguments[n] : groups[2]
    }
    out = out.replacingOccurrences(of: "$ARGUMENTS", with: all)
      .replacingOccurrences(of: "$@", with: all)
    out = replace(out, #"\$(\d)"#) { groups in
      let n = (Int(groups[1]) ?? 1) - 1
      return n >= 0 && n < arguments.count ? arguments[n] : ""
    }
    return out
  }

  private static func replace(_ text: String, _ pattern: String, _ with: ([String]) -> String)
    -> String
  {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    let ns = text as NSString
    var result = ""
    var last = 0
    for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
      result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
      let groups = (0..<m.numberOfRanges).map {
        m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0))
      }
      result += with(groups)
      last = m.range.location + m.range.length
    }
    return result + ns.substring(from: last)
  }

  /// The system prompt's skill list, as pi writes it.
  static func catalog(_ skills: [AgentResource]) -> String? {
    let visible = skills.filter { !$0.manualOnly }
    guard !visible.isEmpty else { return nil }
    var text = """
      # Skills
      Skills hold specialized instructions for particular tasks. When a task matches a skill's description, use Read on its SKILL.md first and follow it. Paths inside a skill are relative to its directory.
      <available_skills>
      """
    // Keep the list within ~32 KB of the system prompt; the rest stay reachable as /skill:name.
    var listed = 0
    for s in visible.prefix(limit) {
      let line = "\n- \(s.name): \(s.description.replacingOccurrences(of: "\n", with: " ")) (\(s.path))"
      if text.utf8.count + line.utf8.count > 32_000 { break }
      text += line
      listed += 1
    }
    if listed < visible.count { text += "\n- … \(visible.count - listed) more skills not listed" }
    return text + "\n</available_skills>"
  }
}

// MARK: - Management (loomd)

extension Store {
  public func agentResources(_ kind: AgentResource.Kind, project: String?) throws -> [AgentResource] {
    let dir = try project.map { id -> URL in
      guard let p = try projects().first(where: { $0.id == id }) else { throw LoomError("Unknown project") }
      return URL(fileURLWithPath: p.path)
    }
    return LoomResources.discover(kind, profile: root, project: dir)
  }

  /// Scaffold a new skill or prompt in Loom's managed folder. Returns the file to edit.
  public func createAgentResource(_ kind: AgentResource.Kind, name: String, description: String?)
    throws -> String
  {
    guard LoomResources.valid(name) else {
      throw LoomError("名称只能用小写字母、数字和单个连字符，最多 64 个字符。")
    }
    let base = LoomResources.managed(kind, profile: root)
    let file =
      kind == .skill
      ? base.appendingPathComponent(name).appendingPathComponent("SKILL.md")
      : base.appendingPathComponent(name + ".md")
    guard !FileManager.default.fileExists(atPath: file.path) else {
      throw LoomError("\(name) 已存在：\(file.path)")
    }
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let summary = description?.replacingOccurrences(of: "\n", with: " ")
      ?? (kind == .skill ? "What this skill does and when to use it." : "What this command asks for.")
    let text =
      kind == .skill
      ? """
        ---
        name: \(name)
        description: \(summary)
        ---

        # \(name)

        Steps the agent should follow. Refer to bundled files with paths relative to this folder.

        """
      : """
        ---
        description: \(summary)
        argument-hint: "[focus]"
        ---
        Describe the task here. Use ${1:-a default} for the first argument or $@ for all of them.

        """
    try text.write(to: file, atomically: true, encoding: .utf8)
    return file.path
  }

  /// Copy a skill folder (or a template file) into Loom's managed folder.
  public func importAgentResource(_ kind: AgentResource.Kind, from path: String) throws -> AgentResource {
    let source = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
    let file = kind == .skill ? source.appendingPathComponent("SKILL.md") : source
    guard let r = LoomResources.load(kind, file: file, source: "loom") else {
      throw LoomError(
        kind == .skill
          ? "没有找到有效的 SKILL.md（需要 name 与 description）：\(file.path)"
          : "不是有效的提示模板（文件名即命令名）：\(file.path)")
    }
    let base = LoomResources.managed(kind, profile: root)
    let target = kind == .skill ? base.appendingPathComponent(r.name) : base.appendingPathComponent(r.name + ".md")
    guard !FileManager.default.fileExists(atPath: target.path) else {
      throw LoomError("\(r.name) 已存在，请先删除：loom \(kind == .skill ? "skill" : "prompt") remove \(r.name)")
    }
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: source, to: target)
    let copied = kind == .skill ? target.appendingPathComponent("SKILL.md") : target
    return LoomResources.load(kind, file: copied, source: "loom") ?? r
  }

  /// Remove a skill or prompt from Loom's managed folder only; other locations belong to the user.
  public func removeAgentResource(_ kind: AgentResource.Kind, name: String) throws {
    guard LoomResources.valid(name) else { throw LoomError("Invalid name") }
    let base = LoomResources.managed(kind, profile: root)
    let target = kind == .skill ? base.appendingPathComponent(name) : base.appendingPathComponent(name + ".md")
    guard FileManager.default.fileExists(atPath: target.path) else {
      throw LoomError("Loom 管理的目录里没有 \(name)。其他位置的文件请自行删除。")
    }
    try FileManager.default.trashItem(at: target, resultingItemURL: nil)
  }
}

extension DaemonClient {
  public func agentResources(_ kind: AgentResource.Kind, project: String? = nil) throws -> [AgentResource] {
    var p = ["kind": kind.rawValue]
    p["project"] = project
    return try rpc("resource.list", p, requiring: ["agentResources"])
  }
  public func createAgentResource(_ kind: AgentResource.Kind, name: String, description: String? = nil)
    throws -> String
  {
    var p = ["kind": kind.rawValue, "name": name, "request": UUID().uuidString]
    p["description"] = description
    return try rpc("resource.create", p, requiring: ["agentResources"])
  }
  public func importAgentResource(_ kind: AgentResource.Kind, from path: String) throws -> AgentResource {
    try rpc(
      "resource.import", ["kind": kind.rawValue, "path": path, "request": UUID().uuidString],
      requiring: ["agentResources"])
  }
  public func removeAgentResource(_ kind: AgentResource.Kind, name: String) throws {
    let _: Bool = try rpc(
      "resource.remove", ["kind": kind.rawValue, "name": name, "request": UUID().uuidString],
      requiring: ["agentResources"])
  }
}
