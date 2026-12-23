import CryptoKit
import Foundation

// Per-turn file snapshots for writable Chat turns in git projects. Each project gets a
// private bare repository under the profile; the user's repository, index, refs, hooks
// and configuration are only read. Undoing a turn (TurnRevert) writes work-tree files only.

/// Counts for the turn card; the files themselves come from `turn.changes`.
public struct ChangeSummary: Codable, Equatable, Sendable {
  public let files, additions, deletions: Int
  /// Another turn ran in the same project meanwhile, so its edits may be mixed in.
  public let overlap: Bool
  /// How many of the files are currently undone; nil from a loomd without undo.
  public var undone: Int? = nil
}

public struct FileChange: Codable, Equatable, Sendable, Identifiable {
  public var id: String { path }
  public let path: String
  /// `added`, `deleted`, `modified` or `typeChanged`.
  public let status: String
  /// Nil for binary files.
  public let additions, deletions: Int?
  /// `applied`, `undone` or `edited` since the turn; nil unless the states were requested.
  public var state: String? = nil
}

public struct TurnChanges: Codable, Sendable {
  public let turn: String
  public let files: [FileChange]
  public let overlap: Bool
  /// Set only when one file was requested.
  public let patch: String?
  public let tooLarge: Bool
}

/// Runs git directly, never through a shell, with hooks, fsmonitor and LFS filters off.
struct Git {
  let executable: URL
  static let shared: Git? = locate()

  private static func locate() -> Git? {
    let fm = FileManager.default
    for path in ["/opt/homebrew/bin/git", "/usr/local/bin/git"] where fm.isExecutableFile(atPath: path) {
      return Git(executable: URL(fileURLWithPath: path))
    }
    // /usr/bin/git is a stub that offers to install developer tools when none exist.
    guard fm.isExecutableFile(atPath: "/usr/bin/git"),
      let select = try? Git(executable: URL(fileURLWithPath: "/usr/bin/xcode-select"))
        .run(["-p"], cwd: nil, plain: true, timeout: 5),
      !select.isEmpty
    else { return nil }
    return Git(executable: URL(fileURLWithPath: "/usr/bin/git"))
  }

  @discardableResult
  func run(
    _ args: [String], cwd: URL?, env extra: [String: String] = [:], input: Data? = nil,
    plain: Bool = false, timeout: TimeInterval = 15, limit: Int = 8 << 20,
    accept: Set<Int32> = [0]
  ) throws -> Data {
    let p = Process()
    p.executableURL = executable
    p.arguments = plain ? args : [
      "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "core.quotePath=false",
      "-c", "filter.lfs.clean=", "-c", "filter.lfs.smudge=", "-c", "filter.lfs.process=",
      "-c", "filter.lfs.required=false",
    ] + args
    var env = [
      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8",
      "GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0",
    ]
    env["HOME"] = ProcessInfo.processInfo.environment["HOME"]
    p.environment = env.merging(extra) { _, new in new }
    if let cwd { p.currentDirectoryURL = cwd }
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    let stdin = input.map { _ in Pipe() }
    p.standardInput = stdin ?? FileHandle.nullDevice
    try p.run()
    if let stdin, let input {
      try? stdin.fileHandleForWriting.write(contentsOf: input)
      try? stdin.fileHandleForWriting.close()
    }
    let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
    var data = Data()
    var overflow = false
    let reader = out.fileHandleForReading
    while case let chunk = reader.availableData, !chunk.isEmpty {
      if data.count + chunk.count > limit { overflow = true } else { data.append(chunk) }
    }
    p.waitUntilExit()
    timer.cancel()
    guard p.terminationReason == .exit, accept.contains(p.terminationStatus) else {
      throw LoomError("git \(args.first ?? "") failed")
    }
    if overflow { throw OutputLimit() }
    return data
  }
  struct OutputLimit: Error {}
}

struct Checkpoints {
  let git: Git
  let root: URL
  static let largeFile = 5 << 20
  private final class Locks: @unchecked Sendable {
    let lock = NSLock()
    var byStore = [String: NSLock]()
  }
  private static let locks = Locks()

  init?(root: URL) {
    guard let git = Git.shared else { return nil }
    self.git = git
    self.root = root.appendingPathComponent("checkpoints")
  }

  private static func lock(_ key: String) -> NSLock {
    locks.lock.withLock {
      if let lock = locks.byStore[key] { return lock }
      let lock = NSLock()
      locks.byStore[key] = lock
      return lock
    }
  }

  private func text(_ data: Data) -> String {
    String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// The private store for a project, or nil when the project is not a git work tree.
  func store(for project: URL) throws -> URL? {
    guard let common = try? text(git.run(["rev-parse", "--git-common-dir"], cwd: project)),
      !common.isEmpty
    else { return nil }
    let userGit = common.hasPrefix("/") ? URL(fileURLWithPath: common)
      : project.appendingPathComponent(common).standardizedFileURL
    let name = SHA256.hash(data: Data(project.path.utf8)).prefix(12)
      .map { String(format: "%02x", $0) }.joined()
    let store = root.appendingPathComponent(name + ".git")
    let fm = FileManager.default
    if !fm.fileExists(atPath: store.appendingPathComponent("HEAD").path) {
      try fm.createDirectory(at: root, withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      try git.run(["init", "--bare", "--quiet", store.path], cwd: nil)
    }
    // Reuse the user's objects instead of copying the repository.
    let alternates = store.appendingPathComponent("objects/info/alternates")
    let objects = userGit.appendingPathComponent("objects").path + "\n"
    if (try? String(contentsOf: alternates, encoding: .utf8)) != objects {
      try fm.createDirectory(at: alternates.deletingLastPathComponent(),
        withIntermediateDirectories: true)
      try objects.write(to: alternates, atomically: true, encoding: .utf8)
    }
    // GIT_DIR is private, so the user's info/exclude would otherwise not apply.
    let exclude = store.appendingPathComponent("info/exclude")
    try fm.createDirectory(at: exclude.deletingLastPathComponent(), withIntermediateDirectories: true)
    let userExclude = (try? Data(contentsOf: userGit.appendingPathComponent("info/exclude"))) ?? Data()
    if (try? Data(contentsOf: exclude)) != userExclude { try userExclude.write(to: exclude) }
    return store
  }

  func env(_ store: URL, project: URL) -> [String: String] {
    ["GIT_DIR": store.path, "GIT_WORK_TREE": project.path,
      "GIT_INDEX_FILE": store.appendingPathComponent("index").path]
  }

  /// Writes the work tree into the private store and returns the tree ID.
  func snapshot(project: URL, store: URL, ref: String) throws -> String {
    let lock = Self.lock(store.path)
    lock.lock()
    defer { lock.unlock() }
    let env = env(store, project: project)
    // Large untracked files (build products, media) are skipped rather than copied.
    let listed = try git.run(["ls-files", "-z", "--others", "--exclude-standard"],
      cwd: project, env: env, limit: 64 << 20)
    var specs = ["."]
    for path in listed.split(separator: 0).prefix(200_000) {
      let name = String(decoding: path, as: UTF8.self)
      let size = (try? FileManager.default.attributesOfItem(
        atPath: project.appendingPathComponent(name).path)[.size] as? Int) ?? 0
      if size > Self.largeFile { specs.append(":(exclude,literal)" + name) }
    }
    let spec = specs.joined(separator: "\0").data(using: .utf8)!
    try git.run(["add", "-A", "--pathspec-from-file=-", "--pathspec-file-nul"],
      cwd: project, env: env, input: spec, timeout: 30)
    let tree = text(try git.run(["write-tree"], cwd: project, env: env))
    guard tree.range(of: "^[0-9a-f]{40,64}$", options: .regularExpression) != nil else {
      throw LoomError("Unexpected snapshot id")
    }
    try git.run(["update-ref", "refs/loom/" + ref, tree], cwd: project, env: env)
    return tree
  }

  func changes(store: URL, before: String, after: String) throws -> [FileChange] {
    let env = ["GIT_DIR": store.path]
    let base = ["diff-tree", "-r", "-z", "--no-renames", before, after]
    let status = try git.run(base + ["--name-status"], cwd: nil, env: env)
    let numbers = try git.run(base + ["--numstat"], cwd: nil, env: env)
    var counts = [String: (Int?, Int?)]()
    // numstat -z: "added\tdeleted\tpath\0"
    for record in numbers.split(separator: 0) {
      let fields = String(decoding: record, as: UTF8.self).split(separator: "\t", maxSplits: 2)
      guard fields.count == 3 else { continue }
      counts[String(fields[2])] = (Int(fields[0]), Int(fields[1]))
    }
    // name-status -z: "M\0path\0"
    let parts = status.split(separator: 0, omittingEmptySubsequences: false)
      .map { String(decoding: $0, as: UTF8.self) }
    var files = [FileChange]()
    var i = 0
    while i + 1 < parts.count {
      let code = parts[i], path = parts[i + 1]
      i += 2
      guard !code.isEmpty, !path.isEmpty else { continue }
      let kind = ["A": "added", "D": "deleted", "T": "typeChanged"][String(code.prefix(1))] ?? "modified"
      let count = counts[path]
      files.append(FileChange(path: path, status: kind, additions: count?.0, deletions: count?.1))
    }
    return files.sorted { $0.path < $1.path }
  }

  /// One file's unified diff, or nil when it exceeds the display budget.
  func patch(store: URL, before: String, after: String, path: String) throws -> String? {
    do {
      let data = try git.run(
        ["diff-tree", "-p", "--no-renames", "--no-color", "--no-ext-diff", before, after, "--",
          ":(literal)" + path],
        cwd: nil, env: ["GIT_DIR": store.path], limit: 512 << 10)
      return String(decoding: data, as: UTF8.self)
    } catch is Git.OutputLimit {
      return nil
    }
  }
}

extension Store {
  func migrateCheckpoints() throws {
    try rows(
      """
      CREATE TABLE IF NOT EXISTS checkpoints(turn TEXT PRIMARY KEY REFERENCES turns(id),
        store TEXT NOT NULL, before TEXT NOT NULL, after TEXT, files INTEGER, additions INTEGER,
        deletions INTEGER, overlap INTEGER NOT NULL DEFAULT 0)
      """)
    if !(try rows("PRAGMA table_info(checkpoints)").contains { $0[1] == "undone" }) {
      try rows("ALTER TABLE checkpoints ADD COLUMN undone INTEGER NOT NULL DEFAULT 0")
    }
  }

  func projectBusy(_ conversation: Conversation, except run: String = "") throws -> Bool {
    guard let project = conversation.project else { return false }
    return !(try rows(
      """
      SELECT 1 FROM turns t JOIN conversations c ON c.id=t.conversation
      WHERE c.project=? AND t.id<>? AND t.status='running' LIMIT 1
      """, [project, run])).isEmpty
  }

  /// Snapshot before a writable Chat turn. Returns a note when the snapshot was skipped.
  func beginCheckpoint(_ run: String, conversation: Conversation, directory: URL) -> String? {
    guard conversation.kind == .chat, conversation.project != nil else { return nil }
    guard let checkpoints = Checkpoints(root: root) else { return "checkpoint unavailable · git not found" }
    do {
      guard let store = try checkpoints.store(for: directory) else { return nil }
      let before = try checkpoints.snapshot(project: directory, store: store, ref: run + "/before")
      let overlap = try projectBusy(conversation, except: run)
      try rows("INSERT INTO checkpoints(turn,store,before,overlap) VALUES(?,?,?,?)",
        [run, store.path, before, overlap ? "1" : "0"])
      return nil
    } catch {
      return "checkpoint skipped · " + error.localizedDescription
    }
  }

  /// Snapshot after the turn, whatever its outcome: a stopped turn may have edited files.
  func finishCheckpoint(_ run: String, conversation: Conversation, directory: URL) -> String? {
    guard let row = try? rows("SELECT store,before FROM checkpoints WHERE turn=?", [run]).first,
      let path = row[0], let before = row[1], let checkpoints = Checkpoints(root: root)
    else { return nil }
    do {
      let store = URL(fileURLWithPath: path)
      let after = try checkpoints.snapshot(project: directory, store: store, ref: run + "/after")
      let files = try checkpoints.changes(store: store, before: before, after: after)
      let overlap = try projectBusy(conversation, except: run)
      try rows(
        """
        UPDATE checkpoints SET after=?,files=?,additions=?,deletions=?,
          overlap=MAX(overlap,?) WHERE turn=?
        """,
        [after, String(files.count), String(files.compactMap(\.additions).reduce(0, +)),
          String(files.compactMap(\.deletions).reduce(0, +)), overlap ? "1" : "0", run])
      return nil
    } catch {
      return "checkpoint skipped · " + error.localizedDescription
    }
  }

  public func turnChanges(_ run: String, path: String? = nil, states: Bool = false) throws -> TurnChanges {
    guard let row = try rows(
      "SELECT store,before,after,overlap FROM checkpoints WHERE turn=?", [run]).first,
      let store = row[0], let before = row[1], let after = row[2]
    else { throw LoomError("这一回合没有改动记录。") }
    guard let checkpoints = Checkpoints(root: root) else { throw LoomError("未找到 git。") }
    let url = URL(fileURLWithPath: store)
    var files = try checkpoints.changes(store: url, before: before, after: after)
    if states, let current = try? turnFileStates(run) {
      for i in files.indices { files[i].state = current[files[i].path] }
    }
    var patch: String?
    var tooLarge = false
    if let path {
      guard files.contains(where: { $0.path == path }) else { throw LoomError("Unknown changed file") }
      patch = try checkpoints.patch(store: url, before: before, after: after, path: path)
      tooLarge = patch == nil
    }
    return TurnChanges(turn: run, files: files, overlap: row[3] == "1", patch: patch,
      tooLarge: tooLarge)
  }
}
