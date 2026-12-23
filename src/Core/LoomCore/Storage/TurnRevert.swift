import Darwin
import Foundation

/// Undo and redo of the files one turn changed. A file is written only while it still holds
/// exactly what the turn left there (or, for redo, what it held before the turn), so later
/// edits by the user or another turn are never lost: those files are reported as conflicts.

public struct TurnRevert: Codable, Equatable, Sendable {
  public struct Conflict: Codable, Equatable, Sendable {
    public let path, reason: String
  }
  public let restored: [String]
  public let conflicts: [Conflict]
}

/// One side of a file in a snapshot. Nil instead of an entry means the file was absent.
private struct TreeEntry: Equatable {
  let mode, object: String
}

extension Checkpoints {
  /// Paths that differ between two snapshots, with the mode and object on each side.
  fileprivate func entries(store: URL, from: String, to: String) throws
    -> [String: (from: TreeEntry?, to: TreeEntry?)]
  {
    let raw = try git.run(
      ["diff-tree", "-r", "-z", "--raw", "--no-renames", "--no-abbrev", from, to], cwd: nil,
      env: ["GIT_DIR": store.path], limit: 64 << 20)
    // ":100644 100755 <object> <object> M\0path\0"
    let parts = raw.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
    var result = [String: (from: TreeEntry?, to: TreeEntry?)]()
    for i in stride(from: 0, to: parts.count - 1, by: 2) {
      let f = parts[i].dropFirst().split(separator: " ").map(String.init)
      guard f.count == 5 else { throw LoomError("Unexpected snapshot difference") }
      func side(_ mode: String, _ object: String) -> TreeEntry? {
        mode == "000000" ? nil : TreeEntry(mode: mode, object: object)
      }
      result[parts[i + 1]] = (side(f[0], f[2]), side(f[1], f[3]))
    }
    return result
  }

  /// The state of each changed file now: `applied`, `undone` or `edited` since the turn.
  func states(project: URL, store: URL, before: String, after: String) throws -> [String: String] {
    let now = try snapshot(project: project, store: store, ref: "now")
    let turn = try entries(store: store, from: before, to: after)
    let since = try entries(store: store, from: after, to: now)
    return turn.reduce(into: [:]) { states, item in
      guard let change = since[item.key] else {
        states[item.key] = "applied"
        return
      }
      states[item.key] = change.to == item.value.from ? "undone" : "edited"
    }
  }

  /// Moves files from one snapshot to the other. `paths` limits it to some of the turn's files.
  func apply(project: URL, store: URL, from: String, to: String, paths: Set<String>?) throws
    -> TurnRevert
  {
    let now = try snapshot(project: project, store: store, ref: "now")
    let turn = try entries(store: store, from: from, to: to)
    let since = try entries(store: store, from: from, to: now)
    if let unknown = paths?.first(where: { turn[$0] == nil }) {
      throw LoomError("这一回合没有改动 \(unknown)。")
    }
    var remove = [String](), write = [String](), conflicts = [TurnRevert.Conflict]()
    for (path, change) in turn.sorted(by: { $0.key < $1.key }) where paths?.contains(path) != false {
      func conflict(_ reason: String) { conflicts.append(.init(path: path, reason: reason)) }
      if let later = since[path] {
        // Already where it should go: nothing to do and nothing to report.
        if later.to != change.to { conflict("之后又被修改过") }
        continue
      }
      if [change.from?.mode, change.to?.mode].contains("160000") {
        conflict("是子模块")
      } else if change.to == nil {
        remove.append(path)
      } else {
        write.append(path)
      }
    }
    var restored = [String]()
    // Removals first: a file may have replaced the folder of another one.
    for path in remove {
      let url = project.appendingPathComponent(path)
      guard Self.hasPlainParents(project, path), unlink(url.path) == 0 else {
        conflicts.append(.init(path: path, reason: "无法删除"))
        continue
      }
      restored.append(path)
      Self.removeEmptyParents(project, path)
    }
    let safe = write.filter { path in
      let reason: String
      if !Self.hasPlainParents(project, path) {
        reason = "所在文件夹已被替换"
      } else if turn[path]?.from == nil, Self.exists(project, path) {
        // Absent from the snapshot but still on disk: ignored, or too large to snapshot.
        reason = "同名文件已存在"
      } else {
        return true
      }
      conflicts.append(.init(path: path, reason: reason))
      return false
    }
    if !safe.isEmpty {
      try git.run(
        ["--literal-pathspecs", "restore", "--source=" + to, "--worktree",
          "--pathspec-from-file=-", "--pathspec-file-nul"],
        cwd: project, env: env(store, project: project),
        input: Data(safe.joined(separator: "\0").utf8), timeout: 60)
      restored += safe
    }
    return TurnRevert(restored: restored.sorted(), conflicts: conflicts.sorted { $0.path < $1.path })
  }

  private static func exists(_ project: URL, _ path: String) -> Bool {
    var info = stat()
    return lstat(project.appendingPathComponent(path).path, &info) == 0
  }

  /// False when a folder on the way is a symbolic link or a file: writing would leave the project.
  private static func hasPlainParents(_ project: URL, _ path: String) -> Bool {
    var url = project
    for part in path.split(separator: "/").dropLast() {
      guard part != "..", part != "." else { return false }
      url.appendPathComponent(String(part))
      var info = stat()
      if lstat(url.path, &info) != 0 { return errno == ENOENT }
      guard info.st_mode & S_IFMT == S_IFDIR else { return false }
    }
    return true
  }

  /// Folders the turn created disappear with their last file; `rmdir` keeps any that hold more.
  private static func removeEmptyParents(_ project: URL, _ path: String) {
    var parts = path.split(separator: "/").dropLast()
    while !parts.isEmpty, rmdir(project.appendingPathComponent(parts.joined(separator: "/")).path) == 0 {
      parts = parts.dropLast()
    }
  }
}

extension Store {
  private func checkpoint(_ run: String) throws -> (
    project: URL, store: URL, before: String, after: String, checkpoints: Checkpoints
  ) {
    guard let row = try rows(
      """
      SELECT k.store,k.before,k.after,t.conversation FROM checkpoints k JOIN turns t ON t.id=k.turn
      WHERE k.turn=?
      """, [run]).first,
      let store = row[0], let before = row[1], let after = row[2], let conversation = row[3]
    else { throw LoomError("这一回合没有改动记录。") }
    guard let checkpoints = Checkpoints(root: root) else { throw LoomError("未找到 git。") }
    return (
      try directory(self.conversation(conversation)), URL(fileURLWithPath: store), before, after,
      checkpoints
    )
  }

  /// Whether each file still has the turn's version. Reads the work tree, so it costs a snapshot.
  func turnFileStates(_ run: String) throws -> [String: String] {
    let k = try checkpoint(run)
    return try k.checkpoints.states(
      project: k.project, store: k.store, before: k.before, after: k.after)
  }

  /// The caller makes sure no turn is running in the project.
  func revertTurn(_ run: String, paths: Set<String>? = nil, redo: Bool = false) throws -> TurnRevert {
    let k = try checkpoint(run)
    let result = try k.checkpoints.apply(
      project: k.project, store: k.store, from: redo ? k.before : k.after,
      to: redo ? k.after : k.before, paths: paths)
    let undone = try turnFileStates(run).values.filter { $0 == "undone" }.count
    try transaction {
      try rows("UPDATE checkpoints SET undone=? WHERE turn=?", [String(undone), run])
      try rows(
        "INSERT INTO events VALUES(?,?,?)",
        [run, "runtime",
          "\(redo ? "redo" : "undo") · \(result.restored.count) files · \(result.conflicts.count) conflicts"])
    }
    return result
  }
}
