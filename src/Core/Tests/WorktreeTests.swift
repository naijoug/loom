import XCTest

@testable import LoomCore

/// Worktrees against real repositories: create, list, merge, remove, restore and what they refuse.
final class WorktreeTests: XCTestCase {
  private var base: URL!
  private var project: URL!
  private var db: Store!
  private var id = ""
  private var git: Git!
  private var env = [String: String]()

  override func setUpWithError() throws {
    guard let git = Git.shared else { throw XCTSkip("git unavailable") }
    self.git = git
    base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    base = base.resolvingSymlinksInPath()
    project = base.appendingPathComponent("project")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try git.run(["init", "-q", "-b", "main"], cwd: project)
    try git.run(["config", "user.name", "t"], cwd: project)
    try git.run(["config", "user.email", "t@example.invalid"], cwd: project)
    env = ["PATH": "/usr/bin:/bin", "HOME": base.path, "GIT_EDITOR": "true"]
    db = try Store(root: base.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    id = try db.register(project.path).id
  }
  override func tearDown() { try? FileManager.default.removeItem(at: base) }

  private func write(_ text: String, _ path: String, in folder: URL? = nil) throws {
    let url = (folder ?? project).appendingPathComponent(path)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: true, encoding: .utf8)
  }
  private func read(_ path: String, in folder: URL? = nil) -> String? {
    try? String(contentsOf: (folder ?? project).appendingPathComponent(path), encoding: .utf8)
  }
  private func commit(_ message: String, in folder: URL? = nil) throws {
    try git.run(["add", "-A"], cwd: folder ?? project)
    try git.run(["commit", "-qm", message], cwd: folder ?? project)
  }
  private func create(_ name: String, base: String? = nil) throws -> Project {
    try db.createWorktree(id, name: name, branch: .new("loom/" + name, base: base), environment: env)
  }
  private func folder(_ p: Project) -> URL { URL(fileURLWithPath: p.path) }

  func testCreateLinksAProjectOnItsOwnBranch() throws {
    try write("one\n", "a.txt")
    try write(".env\nbuild/\n", ".gitignore")
    try write(".env\nREADME-not-ignored\n", ".worktreeinclude")
    try commit("init")
    try write("SECRET=1\n", ".env")
    try write("artifact\n", "build/out")
    try write("not committed\n", "draft.txt")

    let tree = try db.createWorktree(
      id, name: "login fix", branch: .new("loom/login-fix", base: nil), environment: env)
    XCTAssertEqual(tree.name, "login-fix")
    XCTAssertEqual(tree.worktree, WorktreeLink(parent: id, name: "login-fix", base: "main", removed: false, gone: false))
    XCTAssertEqual(tree.path, db.root.path + "/worktrees/project/login-fix")
    XCTAssertEqual(GitHead.read(tree.path)?.branch, "loom/login-fix")
    XCTAssertEqual(read("a.txt", in: folder(tree)), "one\n")
    XCTAssertEqual(read(".env", in: folder(tree)), "SECRET=1\n", "listed in .worktreeinclude")
    XCTAssertNil(read("build/out", in: folder(tree)), "ignored but not listed")
    XCTAssertNil(read("draft.txt", in: folder(tree)), "uncommitted work stays behind")
  }

  func testListCountsChangesAndCommits() throws {
    try write("one\n", "a.txt")
    try commit("init")
    let tree = try create("feature")
    try write("two\n", "a.txt", in: folder(tree))
    try commit("second", in: folder(tree))
    try write("three\n", "b.txt", in: folder(tree))
    try write("main moves on\n", "c.txt")
    try commit("on main")
    // From the worktree itself the list is the same.
    for start in [id, tree.id] {
      let all = try db.worktrees(start, details: true)
      XCTAssertEqual(all.map(\.name), ["project", "feature"])
      XCTAssertEqual(all.map(\.main), [true, false])
      XCTAssertEqual(all.map(\.branch), ["main", "loom/feature"])
      XCTAssertEqual(all[0].project, id)
      XCTAssertEqual([all[1].changed, all[1].ahead, all[1].behind], [1, 1, 1])
      XCTAssertTrue(all[1].managed)
    }
  }

  func testMergeLandsCommitsAndConflictsLeaveNothingBehind() throws {
    try write("one\n", "a.txt")
    try commit("init")
    let tree = try create("feature")
    try write("two\n", "a.txt", in: folder(tree))
    XCTAssertThrowsError(try db.mergeWorktree(tree.id, environment: env)) {
      XCTAssertTrue($0.localizedDescription.contains("未提交"))
    }
    try commit("second", in: folder(tree))
    let merged = try db.mergeWorktree(tree.id, environment: env)
    XCTAssertEqual(merged, WorktreeMerge(into: "main", commits: 1, conflicts: []))
    XCTAssertEqual(read("a.txt"), "two\n")
    XCTAssertThrowsError(try db.mergeWorktree(tree.id, environment: env), "nothing left to merge")

    try write("from main\n", "a.txt")
    try commit("main edit")
    try write("from feature\n", "a.txt", in: folder(tree))
    try commit("feature edit", in: folder(tree))
    let conflict = try db.mergeWorktree(tree.id, environment: env)
    XCTAssertEqual(conflict.conflicts, ["a.txt"])
    XCTAssertEqual(read("a.txt"), "from main\n")
    XCTAssertTrue(try git.run(["status", "--porcelain"], cwd: project).isEmpty)

    // Local edits git would overwrite: refused, and the edit is kept.
    try write("from feature\n", "new.txt", in: folder(tree))
    try write("from main\n", "a.txt", in: folder(tree))
    try commit("resolve", in: folder(tree))
    try write("mine\n", "new.txt")
    XCTAssertThrowsError(try db.mergeWorktree(tree.id, environment: env))
    XCTAssertEqual(read("new.txt"), "mine\n")
  }

  func testRemoveKeepsWorkUnlessForcedAndRestoreBringsItBack() throws {
    try write("one\n", "a.txt")
    try commit("init")
    let tree = try create("feature")
    let chat = try db.create(.chat, project: tree.id, agent: .claude)
    try write("two\n", "a.txt", in: folder(tree))
    XCTAssertThrowsError(try db.removeWorktree(tree.id, force: false, deleteBranch: false, environment: env))
    XCTAssertEqual(read("a.txt", in: folder(tree)), "two\n")
    try commit("second", in: folder(tree))
    XCTAssertThrowsError(try db.removeWorktree(tree.id, force: false, deleteBranch: true, environment: env)) {
      XCTAssertTrue($0.localizedDescription.contains("还没有合并"))
    }
    let removed = try db.removeWorktree(tree.id, force: false, deleteBranch: false, environment: env)
    XCTAssertEqual(removed.worktree?.removed, true)
    XCTAssertEqual(removed.worktree?.gone, false)
    XCTAssertFalse(FileManager.default.fileExists(atPath: tree.path))
    XCTAssertThrowsError(try db.directory(chat)) { XCTAssertTrue($0.localizedDescription.contains("已移除")) }
    XCTAssertEqual(try db.conversation(chat.id).project, tree.id)
    XCTAssertThrowsError(try create("feature"), "its name and branch are still taken")

    let back = try db.restoreWorktree(tree.id, environment: env)
    XCTAssertEqual(back.worktree?.removed, false)
    XCTAssertEqual(read("a.txt", in: folder(back)), "two\n")
    XCTAssertEqual(try db.directory(chat).path, tree.path)

    // Deleted by hand: still restorable, then forced away together with the branch.
    try FileManager.default.removeItem(atPath: tree.path)
    XCTAssertEqual(try db.worktrees(id, details: true).last?.missing, true)
    _ = try db.restoreWorktree(tree.id, environment: env)
    XCTAssertEqual(read("a.txt", in: folder(back)), "two\n")
    try write("dropped\n", "a.txt", in: folder(tree))
    _ = try db.removeWorktree(tree.id, force: true, deleteBranch: true, environment: env)
    XCTAssertEqual(try db.worktreeBranches(id), ["main"])
    XCTAssertThrowsError(try db.restoreWorktree(tree.id, environment: env))
    XCTAssertEqual(try db.projects().first { $0.id == tree.id }?.worktree?.gone, true)

    // The name stays with its conversations, and is free once nothing is left of it.
    XCTAssertThrowsError(try create("feature"))
    try db.delete(conversation: chat.id)()
    let again = try create("feature")
    XCTAssertEqual(again.worktree?.removed, false)
    XCTAssertEqual(read("a.txt", in: folder(again)), "one\n")
  }

  func testOpensWorktreesMadeElsewhereAndExistingBranches() throws {
    try write("one\n", "a.txt")
    try commit("init")
    try git.run(["branch", "review"], cwd: project)
    let outside = base.appendingPathComponent("outside")
    try git.run(["worktree", "add", "-q", "-b", "other", outside.path], cwd: project)
    XCTAssertNil(try db.worktrees(id, details: false).last?.project)
    let opened = try db.openWorktree(id, path: outside.path)
    XCTAssertEqual(opened.worktree, WorktreeLink(parent: id, name: "outside", base: "main", removed: false, gone: false))
    XCTAssertEqual(try db.worktrees(id, details: false).last?.managed, false)
    XCTAssertThrowsError(try db.openWorktree(id, path: project.path))
    XCTAssertThrowsError(try db.openWorktree(id, path: base.path))

    let review = try db.createWorktree(id, name: "评审", branch: .existing("review"), environment: env)
    XCTAssertEqual(GitHead.read(review.path)?.branch, "review")
    XCTAssertThrowsError(
      try db.createWorktree(id, name: "again", branch: .existing("main"), environment: env), "already checked out")
  }

  func testRefusesBadNamesAndRepositoriesWithoutCommits() throws {
    XCTAssertThrowsError(try create("feature")) {
      XCTAssertTrue($0.localizedDescription.contains("还没有提交"))
    }
    try write("one\n", "a.txt")
    try commit("init")
    for name in ["", "../up", "a/b", "-x", ".hidden", "a..b", "x.lock"] {
      XCTAssertThrowsError(try create(name), name)
    }
    XCTAssertThrowsError(try create("ok", base: "missing"))
    XCTAssertThrowsError(try create("ok", base: "--force"))
    XCTAssertEqual(try db.worktrees(id, details: false).count, 1)
    XCTAssertEqual(try db.projects().count, 1)
  }

  func testAFolderInsideTheRepositoryStaysThatFolder() throws {
    try write("one\n", "packages/app/a.txt")
    try commit("init")
    let inner = try db.register(project.appendingPathComponent("packages/app").path)
    let tree = try db.createWorktree(inner.id, name: "x", branch: .new("x", base: nil), environment: env)
    XCTAssertTrue(tree.path.hasSuffix("/x/packages/app"))
    XCTAssertEqual(read("a.txt", in: folder(tree)), "one\n")
    _ = try db.removeWorktree(tree.id, force: false, deleteBranch: true, environment: env)
    XCTAssertEqual(try db.worktrees(inner.id, details: false).count, 1)
  }

  func testChecksBelongToTheRepository() throws {
    try write("one\n", "a.txt")
    try commit("init")
    let tree = try create("feature")
    _ = try db.saveCheckSettings(tree.id, .init(checks: [.init(name: "t", command: "true")], auto: true))
    XCTAssertEqual(try db.checkSettings(id).checks.map(\.command), ["true"])
    XCTAssertEqual(try db.checkSettings(tree.id), try db.checkSettings(id))
  }

  func testHeadWithoutRunningGit() throws {
    XCTAssertNil(GitHead.read(base.path))
    // Each of these must stop at the root folder.
    for path in ["/", "/..", "/usr/..", "/no such folder/at all"] {
      XCTAssertNil(GitHead.read(path), path)
    }
    XCTAssertEqual(GitHead.read(project.path)?.label, "main")
    try write("one\n", "sub/a.txt")
    try commit("init")
    XCTAssertEqual(GitHead.read(project.path + "/sub")?.branch, "main")
    try git.run(["checkout", "-q", "--detach"], cwd: project)
    XCTAssertNil(GitHead.read(project.path)?.branch)
    XCTAssertEqual(GitHead.read(project.path)?.label.count, 8)
  }
}
