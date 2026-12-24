import Foundation

/// Git worktrees: separate checkouts of one repository, each on its own branch, so several
/// agents can work at once. A worktree is a project of its own linked to the project it came
/// from; turns, checks, undo and commits therefore work in it without knowing about worktrees.

/// Marks a project as a worktree of another one.
public struct WorktreeLink: Codable, Equatable, Sendable {
  /// The project it was created from.
  public let parent: String
  public let name: String
  /// The branch it started from and merges back into.
  public let base: String?
  /// Its folder was removed with Loom. The branch and conversations stay, and it can come back.
  public let removed: Bool
  /// Removed together with its branch, so there is nothing to bring back: only its
  /// conversations are left to read.
  public let gone: Bool
}

/// One checkout of a repository, as git and Loom know it.
public struct WorktreeInfo: Codable, Equatable, Sendable, Identifiable {
  public var id: String { path }
  /// The project folder inside the checkout.
  public let path: String
  public let name: String
  /// Nil when HEAD is detached.
  public let branch: String?
  public let head: String?
  /// The repository's original checkout.
  public let main: Bool
  /// The registered project, or nil for a checkout Loom has not opened.
  public let project: String?
  public let base: String?
  /// Loom made it, in its own worktree folder.
  public let managed: Bool
  /// The folder is gone.
  public let missing: Bool
  /// Uncommitted files, and commits the branch has over its base and the other way round.
  public var changed: Int? = nil
  public var ahead: Int? = nil
  public var behind: Int? = nil
}

public struct WorktreeMerge: Codable, Equatable, Sendable {
  public let into: String
  public let commits: Int
  /// Files both branches changed. Not empty means nothing was merged.
  public let conflicts: [String]
}

/// The branch a folder is on, read from git's files without running git.
public struct GitHead: Equatable, Sendable {
  /// Nil when HEAD is detached.
  public let branch: String?
  public let commit: String?
  public var label: String { branch ?? commit.map { String($0.prefix(8)) } ?? "?" }

  /// Nil outside a repository.
  public static func read(_ path: String) -> GitHead? {
    var folder = URL(fileURLWithPath: path)
    while true {
      let dot = folder.appendingPathComponent(".git")
      var directory: ObjCBool = false
      if FileManager.default.fileExists(atPath: dot.path, isDirectory: &directory) {
        var git = dot
        if !directory.boolValue {
          // A linked worktree or submodule: "gitdir: PATH".
          guard let text = try? String(contentsOf: dot, encoding: .utf8), text.hasPrefix("gitdir: ")
          else { return nil }
          let target = text.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines)
          git = URL(fileURLWithPath: target, relativeTo: folder).standardizedFileURL
        }
        guard let head = try? String(contentsOf: git.appendingPathComponent("HEAD"), encoding: .utf8)
        else { return nil }
        let text = head.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.hasPrefix("ref: refs/heads/")
          ? GitHead(branch: String(text.dropFirst(16)), commit: nil) : GitHead(branch: nil, commit: text)
      }
      // Older Foundation gives "/.." as the parent of "/" and can keep adding "..", so the path
      // must get shorter each time; comparing for equality looped forever on macOS 15.
      let up = folder.deletingLastPathComponent()
      if up.path.utf8.count >= folder.path.utf8.count { return nil }
      folder = up
    }
  }
}

/// `git worktree` for one repository, run with the user's environment so their hooks, filters
/// and identity apply.
struct Worktrees {
  struct Entry {
    var path = ""
    var head: String?, branch: String?
    var bare = false
  }
  let git: Git
  let directory: URL
  let environment: [String: String]

  init(_ directory: URL, environment: [String: String]) throws {
    git = try ProjectGit(directory).git
    self.directory = directory
    self.environment = environment
  }

  func text(_ args: [String], in folder: URL? = nil) throws -> String {
    String(decoding: try git.run(args, cwd: folder ?? directory), as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func list() throws -> [Entry] {
    let output = try git.run(["worktree", "list", "--porcelain", "-z"], cwd: directory)
    var entries = [Entry]()
    var current = Entry()
    for part in output.split(separator: 0, omittingEmptySubsequences: false) {
      let line = String(decoding: part, as: UTF8.self)
      if line.isEmpty {
        if !current.path.isEmpty { entries.append(current) }
        current = Entry()
      } else if line.hasPrefix("worktree ") {
        current.path = String(line.dropFirst(9))
      } else if line.hasPrefix("HEAD ") {
        current.head = String(line.dropFirst(5).prefix(8))
      } else if line.hasPrefix("branch refs/heads/") {
        current.branch = String(line.dropFirst(18))
      } else if line == "bare" {
        current.bare = true
      }
    }
    return entries
  }

  /// Where the project folder sits inside its checkout; empty at the top.
  func prefix() throws -> String {
    var prefix = try text(["rev-parse", "--show-prefix"])
    while prefix.hasSuffix("/") { prefix.removeLast() }
    return prefix
  }

  func hasBranch(_ name: String) -> Bool {
    (try? git.run(["show-ref", "--verify", "--quiet", "refs/heads/" + name], cwd: directory)) != nil
  }

  func branches() throws -> [String] {
    try text(["for-each-ref", "--sort=-committerdate", "--format=%(refname:short)", "refs/heads"])
      .split(separator: "\n").map(String.init)
  }

  /// Runs git the way the user would. Throws what git printed.
  @discardableResult
  func user(_ args: [String], in folder: URL? = nil, failure: String, timeout: TimeInterval = 600)
    throws -> String
  {
    var env = environment
    env["PWD"] = (folder ?? directory).path
    let result = try Command(
      program: git.executable, arguments: args, directory: folder ?? directory, environment: env
    ).run(timeout: timeout, cancellation: Cancellation())
    guard !result.timedOut, result.status == 0 else {
      if result.timedOut { throw LoomError(failure + "：超时。") }
      let text = [result.stderr, result.stdout].joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      throw LoomError(text.isEmpty ? failure + "。" : failure + "：\n" + LoomTools.clip(text, limit: 4000))
    }
    return result.stdout
  }

  /// Copies the ignored files that `.worktreeinclude` (gitignore syntax) names, such as `.env`:
  /// a new checkout has none of them.
  func copyIncluded(from source: URL, to target: URL) throws {
    let list = source.appendingPathComponent(".worktreeinclude")
    guard FileManager.default.fileExists(atPath: list.path) else { return }
    func files(_ filter: String) throws -> Set<String> {
      let data = try git.run(
        ["ls-files", "-z", "--others", "--ignored", filter], cwd: source, timeout: 60, limit: 64 << 20)
      return Set(data.split(separator: 0).map { String(decoding: $0, as: UTF8.self) })
    }
    let wanted = try files("--exclude-from=" + list.path).intersection(files("--exclude-standard"))
    for path in wanted.sorted() {
      let to = target.appendingPathComponent(path)
      guard !FileManager.default.fileExists(atPath: to.path) else { continue }
      try FileManager.default.createDirectory(
        at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
      try FileManager.default.copyItem(at: source.appendingPathComponent(path), to: to)
    }
  }
}

/// How a new worktree gets its branch.
public enum WorktreeBranch: Equatable, Sendable {
  /// A new branch from `base`: a branch or commit, by default the current one.
  case new(String, base: String?)
  case existing(String)
}

extension Store {
  func migrateWorktrees() throws {
    try rows(
      """
      CREATE TABLE IF NOT EXISTS worktrees(project TEXT PRIMARY KEY REFERENCES projects(id),
        parent TEXT NOT NULL REFERENCES projects(id), root TEXT NOT NULL, name TEXT NOT NULL,
        branch TEXT, base TEXT, managed INTEGER NOT NULL, removed INTEGER NOT NULL DEFAULT 0)
      """)
  }

  /// Settings that belong to the repository are kept with the project a worktree came from.
  func repositoryProject(_ id: String) throws -> String {
    try rows("SELECT parent FROM worktrees WHERE project=?", [id]).first?[0] ?? id
  }

  /// Loom's worktrees live outside the user's repository and outside Application Support, whose
  /// path has a space that many build scripts cannot handle.
  var worktreeFolder: URL {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return root.path.hasPrefix(support.path + "/")
      ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".loom/worktrees")
      : root.appendingPathComponent("worktrees")
  }

  private struct Record {
    let project, parent, root, name: String
    let branch, base: String?
    let managed, removed: Bool
  }
  private func worktreeRecord(_ id: String) throws -> Record {
    guard let r = try rows(
      "SELECT project,parent,root,name,branch,base,managed,removed FROM worktrees WHERE project=?", [id]
    ).first else { throw LoomError("这个项目不是 Worktree。") }
    return Record(
      project: r[0]!, parent: r[1]!, root: r[2]!, name: r[3]!, branch: r[4], base: r[5],
      managed: r[6] == "1", removed: r[7] == "1")
  }

  /// Every checkout of the project's repository, the original first. `details` also counts
  /// uncommitted files and commits, which runs git once or twice per checkout.
  func worktrees(_ id: String, details: Bool) throws -> [WorktreeInfo] {
    let parent = try repositoryProject(id)
    let git = try Worktrees(projectDirectory(parent), environment: [:])
    let prefix = try git.prefix()
    let entries = try git.list().filter { !$0.bare }
    let known = Dictionary(try projects().map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
    let managed = Set(
      try rows("SELECT project FROM worktrees WHERE managed=1").compactMap { $0[0] })
    let home = entries.first?.branch
    var result = [WorktreeInfo]()
    for (index, entry) in entries.enumerated() {
      let root = URL(fileURLWithPath: entry.path).resolvingSymlinksInPath()
      let folder = prefix.isEmpty ? root : root.appendingPathComponent(prefix)
      let project = known[folder.path]
      let main = index == 0
      let base = main ? nil : project?.worktree?.base ?? home
      var info = WorktreeInfo(
        path: folder.path, name: project?.worktree?.name ?? root.lastPathComponent,
        branch: entry.branch, head: entry.head, main: main, project: project?.id, base: base,
        managed: project.map { managed.contains($0.id) } ?? false,
        missing: !FileManager.default.fileExists(atPath: folder.path))
      if details, !info.missing {
        let status = try? git.git.run(
          ["status", "--porcelain", "-z", "--untracked-files=normal", "--no-renames"], cwd: root,
          timeout: 60, limit: 32 << 20)
        info.changed = status.map { $0.split(separator: 0).count }
        if let base, base != entry.branch,
          let counts = try? git.text(
            ["rev-list", "--left-right", "--count", base + "...HEAD", "--"], in: root)
        {
          let n = counts.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
          if n.count == 2 { (info.behind, info.ahead) = (n[0], n[1]) }
        }
      }
      result.append(info)
    }
    return result
  }

  func worktreeBranches(_ id: String) throws -> [String] {
    try Worktrees(projectDirectory(repositoryProject(id)), environment: [:]).branches()
  }

  private static func worktreeName(_ raw: String) throws -> String {
    let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      .components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: "-")
    guard name.range(of: #"^[\p{L}\p{N}][\p{L}\p{N}._-]{0,59}$"#, options: .regularExpression) != nil,
      !name.contains(".."), !name.hasSuffix("."), !name.hasSuffix(".lock")
    else { throw LoomError("Worktree 名称用字母、数字、连字符或下划线，最多 60 个字符。") }
    return name
  }

  private func link(
    _ folder: URL, parent: String, root: URL, name: String, branch: String?, base: String?, managed: Bool
  ) throws -> Project {
    try transaction {
      let project = try register(folder.path)
      try rows(
        """
        INSERT INTO worktrees VALUES(?,?,?,?,?,?,?,0) ON CONFLICT(project) DO UPDATE SET
          parent=excluded.parent,root=excluded.root,name=excluded.name,branch=excluded.branch,
          base=excluded.base,managed=excluded.managed,removed=0
        """, [project.id, parent, root.path, name, branch, base, managed ? "1" : "0"])
      return try projects().first { $0.id == project.id } ?? project
    }
  }

  func createWorktree(
    _ id: String, name rawName: String, branch: WorktreeBranch, environment: [String: String]
  ) throws -> Project {
    let parent = try repositoryProject(id)
    let directory = try projectDirectory(parent)
    let git = try Worktrees(directory, environment: environment)
    let name = try Self.worktreeName(rawName)
    let head = try? git.text(["symbolic-ref", "--short", "--quiet", "HEAD"])
    var args = ["worktree", "add", "--quiet"]
    // Two repositories may share a folder name.
    let label = directory.lastPathComponent
    let twin = try projects().contains {
      $0.id != parent && $0.worktree == nil && URL(fileURLWithPath: $0.path).lastPathComponent == label
    }
    let root = worktreeFolder.appendingPathComponent(twin ? label + "-" + parent.prefix(4).lowercased() : label)
      .appendingPathComponent(name)
    guard !FileManager.default.fileExists(atPath: root.path),
      // A deleted worktree keeps its name only for the conversations that are still about it.
      try rows(
        """
        SELECT 1 FROM worktrees w WHERE root=? AND (removed=0 OR branch IS NOT NULL
          OR EXISTS(SELECT 1 FROM conversations c WHERE c.project=w.project))
        """, [root.path]).isEmpty
    else { throw LoomError("已经有名为「\(name)」的 Worktree，请换一个名称。") }
    let branchName: String, base: String?
    switch branch {
    case .new(let wanted, let from):
      branchName = wanted
      guard (try? git.git.run(["check-ref-format", "--branch", wanted], cwd: directory)) != nil,
        !wanted.hasPrefix("-")
      else { throw LoomError("分支名「\(wanted)」无效。") }
      guard !git.hasBranch(wanted) else { throw LoomError("分支「\(wanted)」已存在，请换一个名称，或改用已有分支。") }
      let start = from ?? "HEAD"
      guard !start.hasPrefix("-"),
        let commit = try? git.text(["rev-parse", "--verify", "--quiet", start + "^{commit}"])
      else { throw LoomError(from == nil ? "这个仓库还没有提交，先提交一次再新建 Worktree。" : "找不到分支「\(start)」。") }
      base = from.flatMap { git.hasBranch($0) ? $0 : nil } ?? head
      args += ["--no-track", "-b", wanted, root.path, commit]
    case .existing(let wanted):
      guard git.hasBranch(wanted) else { throw LoomError("找不到分支「\(wanted)」。") }
      if let used = try git.list().first(where: { $0.branch == wanted }) {
        throw LoomError("分支「\(wanted)」已在 \(used.path) 检出。")
      }
      branchName = wanted
      base = head == wanted ? nil : head
      args += [root.path, wanted]
    }
    try FileManager.default.createDirectory(
      at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
    try git.user(args, failure: "无法新建 Worktree")
    do {
      let prefix = try git.prefix()
      let top = URL(fileURLWithPath: try git.text(["rev-parse", "--show-toplevel"]))
      try git.copyIncluded(from: top, to: root)
      let folder = prefix.isEmpty ? root : root.appendingPathComponent(prefix)
      // A project folder that is not committed yet is missing from the new checkout.
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      return try link(
        folder, parent: parent, root: root.resolvingSymlinksInPath(), name: name, branch: branchName,
        base: base, managed: true)
    } catch {
      _ = try? git.user(["worktree", "remove", "--force", root.path], failure: "")
      if case .new = branch { _ = try? git.user(["branch", "-D", "--", branchName], failure: "") }
      throw error
    }
  }

  /// Registers a checkout made elsewhere, for example by `git worktree add` or another tool.
  func openWorktree(_ id: String, path: String) throws -> Project {
    let parent = try repositoryProject(id)
    let wanted = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    let list = try worktrees(parent, details: false)
    guard let info = list.first(where: { $0.path == wanted }), !info.missing else {
      throw LoomError("\(path) 不是这个项目的 Worktree。")
    }
    guard !info.main, info.project != parent else { throw LoomError("这是项目本身的目录。") }
    if let project = info.project, let known = try projects().first(where: { $0.id == project }),
      known.worktree?.removed == false { return known }
    let folder = URL(fileURLWithPath: info.path)
    let root = try Worktrees(folder, environment: [:]).text(["rev-parse", "--show-toplevel"])
    return try link(
      folder, parent: parent, root: URL(fileURLWithPath: root), name: info.name, branch: info.branch,
      base: list.first?.branch, managed: false)
  }

  /// Removes the folder. Refuses to drop uncommitted work unless `force`. The branch stays
  /// unless `deleteBranch`, which git refuses for unmerged commits, again unless `force`.
  func removeWorktree(
    _ id: String, force: Bool, deleteBranch: Bool, environment: [String: String]
  ) throws -> Project {
    let record = try worktreeRecord(id)
    let git = try Worktrees(projectDirectory(record.parent), environment: environment)
    let entry = try git.list().first {
      URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().path == record.root
    }
    let branch = entry?.branch ?? record.branch
    if deleteBranch, !force, let branch, let base = record.base ?? (try? git.list().first?.branch) {
      let count = try? git.text(["rev-list", "--count", base + ".." + branch, "--"])
      if let count, count != "0" { throw LoomError("分支「\(branch)」有 \(count) 个提交还没有合并到 \(base)。") }
    }
    if entry != nil {
      let present = FileManager.default.fileExists(atPath: record.root)
      if present, !force {
        let changed = try git.git.run(["status", "--porcelain", "-z"], cwd: URL(fileURLWithPath: record.root))
        if !changed.isEmpty {
          throw LoomError("Worktree「\(record.name)」还有 \(changed.split(separator: 0).count) 个未提交的文件。")
        }
      }
      try git.user(
        ["worktree", "remove"] + (force || !present ? ["--force"] : []) + [record.root],
        failure: "无法移除 Worktree")
    }
    try rows("UPDATE worktrees SET removed=1,branch=? WHERE project=?", [branch, id])
    if deleteBranch, let branch, git.hasBranch(branch) {
      try git.user(["branch", "-D", "--", branch], failure: "Worktree 已移除，但分支没有删除")
      try rows("UPDATE worktrees SET branch=NULL WHERE project=?", [id])
    }
    guard let project = try projects().first(where: { $0.id == id }) else { throw LoomError("Unknown project") }
    return project
  }

  /// Checks the branch out again at the same place, so its conversations can continue.
  func restoreWorktree(_ id: String, environment: [String: String]) throws -> Project {
    let record = try worktreeRecord(id)
    let git = try Worktrees(projectDirectory(record.parent), environment: environment)
    if !FileManager.default.fileExists(atPath: record.root) {
      guard let branch = record.branch, git.hasBranch(branch) else {
        throw LoomError("分支「\(record.branch ?? "?")」已经不在，无法恢复这个 Worktree。")
      }
      try FileManager.default.createDirectory(
        at: URL(fileURLWithPath: record.root).deletingLastPathComponent(), withIntermediateDirectories: true)
      try git.user(
        ["worktree", "add", "--quiet", "--force", record.root, branch], failure: "无法恢复 Worktree")
      try? git.copyIncluded(
        from: URL(fileURLWithPath: git.text(["rev-parse", "--show-toplevel"])),
        to: URL(fileURLWithPath: record.root))
    }
    try rows("UPDATE worktrees SET removed=0 WHERE project=?", [id])
    guard let project = try projects().first(where: { $0.id == id }) else { throw LoomError("Unknown project") }
    return project
  }

  /// The checkout that has the worktree's base branch, where a merge happens.
  func mergeTarget(_ id: String) throws -> WorktreeInfo {
    let all = try worktrees(id, details: false)
    guard let own = all.first(where: { $0.project == id }) else { throw LoomError("Worktree 已不在。") }
    guard let base = own.base, base != own.branch else { throw LoomError("没有可以合并到的分支。") }
    guard let target = all.first(where: { $0.branch == base && !$0.missing }) else {
      throw LoomError("\(base) 没有在任何目录检出。请先在项目目录切换到 \(base)。")
    }
    return target
  }

  /// Merges the branch into its base. A conflict is undone and reported; nothing half-merged is left.
  func mergeWorktree(_ id: String, environment: [String: String]) throws -> WorktreeMerge {
    let target = try mergeTarget(id)
    let record = try worktreeRecord(id)
    let own = URL(fileURLWithPath: record.root)
    let git = try Worktrees(own, environment: environment)
    guard let branch = try? git.text(["symbolic-ref", "--short", "--quiet", "HEAD"]) else {
      throw LoomError("这个 Worktree 没有处在分支上。")
    }
    guard try git.git.run(["status", "--porcelain", "-z"], cwd: own).isEmpty else {
      throw LoomError("Worktree 里还有未提交的改动，请先提交。")
    }
    let into = target.branch ?? ""
    let folder = URL(fileURLWithPath: target.path)
    let count = Int(try git.text(["rev-list", "--count", into + ".." + branch, "--"])) ?? 0
    guard count > 0 else { throw LoomError("\(branch) 没有比 \(into) 更新的提交。") }
    let merging = { (try? git.git.run(["rev-parse", "--verify", "--quiet", "MERGE_HEAD"], cwd: folder)) != nil }
    guard !merging() else { throw LoomError("\(into) 所在目录有一次没有完成的合并，请先处理。") }
    do {
      try git.user(["merge", "--no-edit", branch], in: folder, failure: "合并失败")
    } catch {
      guard merging() else { throw error }
      let conflicts = (try? git.git.run(["diff", "--name-only", "-z", "--diff-filter=U"], cwd: folder)) ?? Data()
      try git.user(["merge", "--abort"], in: folder, failure: "合并有冲突，且无法撤回，请到 \(folder.path) 处理")
      let files = conflicts.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
      // For instance a commit hook refused: that is an error, not a conflict.
      if files.isEmpty { throw error }
      return WorktreeMerge(into: into, commits: 0, conflicts: files)
    }
    return WorktreeMerge(into: into, commits: count, conflicts: [])
  }
}
