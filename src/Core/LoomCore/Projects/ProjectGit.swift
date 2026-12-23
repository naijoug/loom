import Foundation

/// A project's uncommitted changes against HEAD, and commits the user asks for. Reading never
/// writes to the repository; committing uses the user's own git identity, hooks and signing.

public struct ProjectChanges: Codable, Sendable {
  /// Nil when HEAD is detached.
  public let branch: String?
  /// Short id of the last commit; nil before the first one.
  public let head: String?
  /// `added`, `deleted`, `modified`, `typeChanged`, `untracked` or `conflicted`, relative to the project.
  public let files: [FileChange]
  /// Set only when one file was requested.
  public let patch: String?
  public let tooLarge: Bool
}

public struct ProjectCommit: Codable, Sendable {
  public let id, summary: String
}

struct ProjectGit {
  let git: Git
  let directory: URL
  private static let emptyTree = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

  /// Throws when git is missing or the folder is not inside a work tree.
  init(_ directory: URL) throws {
    guard let git = Git.shared else { throw LoomError("未找到 git。") }
    self.git = git
    self.directory = directory
    guard (try? text(["rev-parse", "--is-inside-work-tree"])) == "true" else {
      throw LoomError("这个项目不是 git 仓库。")
    }
  }

  private func text(_ args: [String]) throws -> String {
    String(decoding: try git.run(args, cwd: directory), as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func changes(path: String? = nil) throws -> ProjectChanges {
    let head = try? text(["rev-parse", "--verify", "--quiet", "HEAD"])
    let base = head ?? Self.emptyTree
    let prefix = try text(["rev-parse", "--show-prefix"])
    let status = try git.run(
      ["status", "--porcelain=v2", "-z", "--untracked-files=all", "--no-renames", "--ignore-submodules=dirty",
        "--", "."], cwd: directory, timeout: 60, limit: 32 << 20)
    let numbers = try git.run(
      ["diff", "--numstat", "-z", "--no-renames", "--no-ext-diff", "--no-textconv", "--relative", base,
        "--", "."], cwd: directory, timeout: 60, limit: 32 << 20)
    var counts = [String: (Int?, Int?)]()
    for record in numbers.split(separator: 0) {
      let f = String(decoding: record, as: UTF8.self).split(separator: "\t", maxSplits: 2)
      if f.count == 3 { counts[String(f[2])] = (Int(f[0]), Int(f[1])) }
    }
    var files = [FileChange]()
    for record in status.split(separator: 0) {
      let line = String(decoding: record, as: UTF8.self)
      // "1 XY sub mH mI mW hH hI path", "u XY sub m1 m2 m3 mW h1 h2 h3 path" or "? path".
      let kind: String, fields: Int
      switch line.first {
      case "1": (kind, fields) = (Self.kind(line.dropFirst(2).prefix(2)), 8)
      case "u": (kind, fields) = ("conflicted", 10)
      case "?": (kind, fields) = ("untracked", 1)
      default: continue
      }
      let parts = line.split(separator: " ", maxSplits: fields, omittingEmptySubsequences: false)
      guard parts.count == fields + 1, parts[fields].hasPrefix(prefix) else { continue }
      let name = String(parts[fields].dropFirst(prefix.count))
      guard !name.isEmpty, !name.hasSuffix("/") else { continue }
      let count = kind == "untracked" ? (lines(name), 0) : counts[name] ?? (nil, nil)
      files.append(FileChange(path: name, status: kind, additions: count.0, deletions: count.1))
    }
    files.sort { $0.path < $1.path }
    var patch: String?
    var tooLarge = false
    if let path {
      guard let file = files.first(where: { $0.path == path }) else {
        throw LoomError("\(path) 没有未提交的改动。")
      }
      do {
        let options = ["--no-color", "--no-ext-diff", "--no-textconv", "--no-renames"]
        let data = file.status == "untracked"
          ? try git.run(
            ["diff", "--no-index"] + options + ["--", "/dev/null", path], cwd: directory,
            limit: 512 << 10, accept: [0, 1])
          : try git.run(
            ["--literal-pathspecs", "diff"] + options + ["--relative", base, "--", path],
            cwd: directory, limit: 512 << 10)
        patch = String(decoding: data, as: UTF8.self)
      } catch is Git.OutputLimit { tooLarge = true }
    }
    let branch = try? text(["symbolic-ref", "--short", "--quiet", "HEAD"])
    return ProjectChanges(
      branch: branch, head: head.map { String($0.prefix(8)) }, files: files, patch: patch,
      tooLarge: tooLarge)
  }

  private static func kind(_ xy: Substring) -> String {
    if xy.contains("D") { return "deleted" }
    if xy.contains("A") { return "added" }
    return xy.contains("T") ? "typeChanged" : "modified"
  }

  /// Lines of a new file; nil for binary, large or unreadable ones.
  private func lines(_ path: String) -> Int? {
    let url = directory.appendingPathComponent(path)
    guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
      info.isRegularFile == true, (info.fileSize ?? 0) <= 1 << 20,
      let data = try? Data(contentsOf: url), !data.prefix(8192).contains(0)
    else { return nil }
    let breaks = data.reduce(0) { $1 == 10 ? $0 + 1 : $0 }
    return breaks + (data.isEmpty || data.last == 10 ? 0 : 1)
  }

  /// Commits the current content of `paths` and nothing else: what the user has staged for
  /// other files stays staged and uncommitted.
  func commit(message: String, paths: [String], environment: [String: String]) throws -> ProjectCommit {
    let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !message.isEmpty, message.utf8.count <= 32_768, !message.contains("\0") else {
      throw LoomError("请填写提交说明。")
    }
    let current = try changes().files
    let wanted = Set(paths)
    let chosen = current.filter { wanted.contains($0.path) }
    guard !chosen.isEmpty, chosen.count == wanted.count else {
      throw LoomError(chosen.isEmpty ? "请选择要提交的文件。" : "有文件已经没有改动，请刷新后重试。")
    }
    guard !chosen.contains(where: { $0.status == "conflicted" }) else {
      throw LoomError("请先解决合并冲突，再提交。")
    }
    let untracked = chosen.filter { $0.status == "untracked" }.map(\.path)
    func run(_ args: [String], paths: [String], timeout: TimeInterval) throws -> Command.Result {
      var command = Command(
        program: git.executable, arguments: ["--literal-pathspecs"] + args
          + ["--pathspec-from-file=-", "--pathspec-file-nul"],
        directory: directory, environment: environment)
      command.input = Data(paths.joined(separator: "\0").utf8)
      return try command.run(timeout: timeout, cancellation: Cancellation())
    }
    func check(_ r: Command.Result, _ fallback: String) throws {
      guard r.timedOut || r.status != 0 else { return }
      if r.timedOut { throw LoomError(fallback + "：超时。") }
      let text = [r.stderr, r.stdout].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
      throw LoomError(text.isEmpty ? fallback : fallback + "：\n" + LoomTools.clip(text, limit: 4000))
    }
    // `commit --only` ignores files git does not know, so introduce new ones without content.
    if !untracked.isEmpty {
      try check(run(["add", "--intent-to-add"], paths: untracked, timeout: 60), "无法加入新文件")
    }
    do {
      // Hooks may build or test.
      try check(
        run(["commit", "--only", "-m", message], paths: chosen.map(\.path), timeout: 900), "提交失败")
    } catch {
      if !untracked.isEmpty { _ = try? run(["reset", "-q"], paths: untracked, timeout: 60) }
      throw error
    }
    let line = try text(["log", "-1", "--format=%h%x09%s"]).split(separator: "\t", maxSplits: 1)
    return ProjectCommit(id: String(line.first ?? ""), summary: line.count > 1 ? String(line[1]) : "")
  }
}

extension Store {
  func projectDirectory(_ id: String) throws -> URL {
    guard let project = try projects().first(where: { $0.id == id }) else {
      throw LoomError("Unknown project")
    }
    let path = project.path
    if let worktree = project.worktree, !FileManager.default.fileExists(atPath: path) {
      throw LoomError("Worktree「\(worktree.name)」已移除。")
    }
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue
    else { throw LoomError("Project moved or unavailable") }
    return URL(fileURLWithPath: path)
  }
}
