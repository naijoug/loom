import XCTest

@testable import LoomCore

/// Undoing a turn, committing chosen files, project checks and the shared command runner.
final class ReviewLoopTests: XCTestCase {
  private var base: URL!
  private var project: URL!
  private var git: Git!

  override func setUpWithError() throws {
    guard let git = Git.shared else { throw XCTSkip("git unavailable") }
    self.git = git
    base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .resolvingSymlinksInPath()
    project = base.appendingPathComponent("project")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try git.run(["init", "-q", "-b", "main"], cwd: project)
    try git.run(["config", "user.name", "t"], cwd: project)
    try git.run(["config", "user.email", "t@example.invalid"], cwd: project)
  }
  override func tearDown() { try? FileManager.default.removeItem(at: base) }

  private func write(_ path: String, _ text: String) throws {
    let url = project.appendingPathComponent(path)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: true, encoding: .utf8)
  }
  private func read(_ path: String) -> String? {
    try? String(contentsOf: project.appendingPathComponent(path), encoding: .utf8)
  }
  private func remove(_ path: String) throws {
    try FileManager.default.removeItem(at: project.appendingPathComponent(path))
  }
  private func commitAll() throws {
    try git.run(["add", "-A"], cwd: project)
    try git.run(["commit", "-qm", "init"], cwd: project)
  }
  private func turn(_ body: () throws -> Void) throws -> Store {
    let db = try Store(root: base.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    let chat = try db.create(.chat, project: db.register(project.path).id, agent: .claude)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t',?,'t','q','completed')",
      [chat.id])
    XCTAssertNil(db.beginCheckpoint("t", conversation: chat, directory: project))
    try body()
    XCTAssertNil(db.finishCheckpoint("t", conversation: chat, directory: project))
    return db
  }

  func testUndoRestoresEveryKindOfChangeAndRedoPutsItBack() throws {
    try write("edit.txt", "one\n")
    try write("gone/deep.txt", "kept\n")
    try write("run.sh", "#!/bin/sh\n")
    try write("shape", "a file\n")
    try write("名字 *.txt", "old\n")
    try write("名字 x.txt", "must not match the pattern above\n")
    try commitAll()
    let index = try Data(contentsOf: project.appendingPathComponent(".git/index"))
    let db = try turn {
      try write("edit.txt", "two\n")
      try remove("gone")
      try write("made/by/turn.txt", "new\n")
      try FileManager.default.setAttributes(
        [.posixPermissions: 0o755], ofItemAtPath: project.appendingPathComponent("run.sh").path)
      try remove("shape")
      try write("shape/inside.txt", "now a folder\n")
      try write("名字 *.txt", "new\n")
    }
    XCTAssertEqual(Set(try db.turnFileStates("t").values), ["applied"])
    let undone = try db.revertTurn("t")
    XCTAssertEqual(undone.conflicts, [])
    XCTAssertEqual(undone.restored.count, 7)
    XCTAssertEqual(read("edit.txt"), "one\n")
    XCTAssertEqual(read("gone/deep.txt"), "kept\n")
    XCTAssertEqual(read("shape"), "a file\n")
    XCTAssertEqual(read("名字 *.txt"), "old\n")
    XCTAssertEqual(read("名字 x.txt"), "must not match the pattern above\n")
    XCTAssertFalse(FileManager.default.fileExists(atPath: project.appendingPathComponent("made").path))
    XCTAssertFalse(
      FileManager.default.isExecutableFile(atPath: project.appendingPathComponent("run.sh").path))
    XCTAssertEqual(Set(try db.turnFileStates("t").values), ["undone"])
    XCTAssertEqual(try db.rows("SELECT undone FROM checkpoints").first?[0], "7")
    XCTAssertEqual(try db.revertTurn("t"), TurnRevert(restored: [], conflicts: []))
    XCTAssertEqual(try Data(contentsOf: project.appendingPathComponent(".git/index")), index)

    XCTAssertEqual(try db.revertTurn("t", redo: true).restored.count, 7)
    XCTAssertEqual(read("edit.txt"), "two\n")
    XCTAssertEqual(read("shape/inside.txt"), "now a folder\n")
    XCTAssertFalse(FileManager.default.fileExists(atPath: project.appendingPathComponent("gone").path))
    XCTAssertEqual(try db.rows("SELECT undone FROM checkpoints").first?[0], "0")
  }

  func testUndoKeepsLaterEditsAndNeverLeavesTheProject() throws {
    try write("a.txt", "one\n")
    try write("b.txt", "one\n")
    try write("dir/c.txt", "one\n")
    try write("ignored.log", "")
    try write(".gitignore", "")
    try commitAll()
    let db = try turn {
      try write("a.txt", "turn\n")
      try write("b.txt", "turn\n")
      try write("dir/c.txt", "turn\n")
      try remove("ignored.log")
      try write(".gitignore", "*.log\n")
    }
    try write("a.txt", "mine\n")
    // The same name now holds an ignored file, which no snapshot can see.
    try write("ignored.log", "private\n")
    let outside = base.appendingPathComponent("outside")
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    try "turn\n".write(to: outside.appendingPathComponent("c.txt"), atomically: true, encoding: .utf8)
    try remove("dir")
    try FileManager.default.createSymbolicLink(
      at: project.appendingPathComponent("dir"), withDestinationURL: outside)

    XCTAssertThrowsError(try db.revertTurn("t", paths: ["nope.txt"]))
    XCTAssertEqual(try db.revertTurn("t", paths: ["b.txt"]).restored, ["b.txt"])
    let result = try db.revertTurn("t")
    XCTAssertEqual(result.restored, [".gitignore"])
    XCTAssertEqual(result.conflicts.map(\.path), ["a.txt", "dir/c.txt", "ignored.log"])
    XCTAssertEqual(read("a.txt"), "mine\n")
    XCTAssertEqual(read("ignored.log"), "private\n")
    XCTAssertEqual(
      try String(contentsOf: outside.appendingPathComponent("c.txt"), encoding: .utf8), "turn\n")
  }

  func testChangesAndCommitInSubfolderBeforeFirstCommit() throws {
    try write("top.txt", "outside the project folder\n")
    try write("sub/new.txt", "1\n2")
    try write("sub/:(top)odd.txt", "x\n")
    let sub = try ProjectGit(project.appendingPathComponent("sub"))
    let first = try sub.changes(path: "new.txt")
    XCTAssertNil(first.head)
    XCTAssertEqual(first.branch, "main")
    XCTAssertEqual(first.files.map(\.path), [":(top)odd.txt", "new.txt"])
    XCTAssertEqual(first.files.map(\.additions), [1, 2])
    XCTAssertTrue(try XCTUnwrap(first.patch).contains("+2"))
    let environment = ProcessInfo.processInfo.environment
    XCTAssertThrowsError(try sub.commit(message: " ", paths: ["new.txt"], environment: environment))
    XCTAssertThrowsError(try sub.commit(message: "m", paths: ["missing"], environment: environment))
    let commit = try sub.commit(
      message: "first\n\nbody", paths: [":(top)odd.txt", "new.txt"], environment: environment)
    XCTAssertEqual(commit.summary, "first")
    let files = try git.run(["show", "--name-only", "--format=", "-z", "HEAD"], cwd: project)
    XCTAssertEqual(
      String(decoding: files, as: UTF8.self).split(separator: "\0").map(String.init),
      ["sub/:(top)odd.txt", "sub/new.txt"])
    XCTAssertEqual(try ProjectGit(project).changes().files.map(\.path), ["top.txt"])
    try remove("sub/new.txt")
    XCTAssertEqual(try sub.changes().files.map(\.status), ["deleted"])
    _ = try sub.commit(message: "drop", paths: ["new.txt"], environment: environment)
    XCTAssertEqual(try sub.changes().files, [])
  }

  func testCheckRules() throws {
    XCTAssertEqual(ProjectCheckRules.round(of: "check-fix:2:abc"), 2)
    XCTAssertEqual(ProjectCheckRules.round(of: "anything"), 0)
    let clean = try ProjectCheckRules.validate(
      .init(checks: [.init(name: "", command: " swift test "), .init(name: "x", command: " ")], auto: true, rounds: 99))
    XCTAssertEqual(clean.checks, [.init(name: "swift test", command: "swift test")])
    XCTAssertEqual(clean.rounds, ProjectCheckRules.maximumRounds)
    XCTAssertFalse(try ProjectCheckRules.validate(.init(checks: [], auto: true)).auto)
    try write("Package.swift", "")
    try write("package.json", #"{"scripts":{"test":"x","lint":"y"}}"#)
    try write("pnpm-lock.yaml", "")
    XCTAssertEqual(
      ProjectCheckRules.suggest(project).map(\.command),
      ["swift build", "swift test", "pnpm run lint", "pnpm run test"])
    let prompt = ProjectCheckRules.fixPrompt(
      .init(name: "测试", command: "t", state: "failed", exit: 2, output: "```\ninner\n```"))
    XCTAssertTrue(prompt.contains("退出码 2"))
    XCTAssertTrue(prompt.contains("````\n```\ninner"))
    XCTAssertEqual(LiveChecks.text(Data("\u{1B}[31mred\u{1B}[0m\r\n10%\r100%\n".utf8)), "red\n100%\n")
  }

  func testInterruptedCheckRunIsClosedAtStartup() throws {
    let db = try Store(root: base.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    let id = try db.register(project.path).id
    try db.saveCheckRun(
      .init(
        id: "r", project: id, conversation: nil, turn: nil, state: "running", auto: false,
        steps: [
          .init(name: "a", command: "a", state: "running", output: ""),
          .init(name: "b", command: "b", state: "waiting", output: ""),
        ], started: 1))
    try db.reconcileCheckRuns()
    let run = try XCTUnwrap(db.latestCheckRun(project: id))
    XCTAssertEqual(run.state, "stopped")
    XCTAssertEqual(run.steps.map(\.state), ["stopped", "skipped"])
  }

  func testCommandMergesOutputFeedsInputAndKillsItsGroup() throws {
    func command(_ script: String) -> Command {
      Command(
        program: URL(fileURLWithPath: "/bin/zsh"), arguments: ["-c", script], directory: project,
        environment: ["PATH": "/usr/bin:/bin"], merged: true)
    }
    var cat = command("cat; echo err >&2; exit 3")
    cat.input = Data("in\n".utf8)
    let result = try cat.run(timeout: 5, cancellation: Cancellation())
    XCTAssertEqual(result.stdout, "in\nerr\n")
    XCTAssertEqual(result.status, 3)
    let began = Date()
    let left = try command("sleep 30 & echo $!").run(
      timeout: 5, cancellation: Cancellation(), reapGroup: true)
    XCTAssertLessThan(Date().timeIntervalSince(began), 3)
    let pid = try XCTUnwrap(Int32(left.stdout.trimmingCharacters(in: .whitespacesAndNewlines)))
    for _ in 0..<50 where kill(pid, 0) == 0 { usleep(20_000) }
    XCTAssertNotEqual(kill(pid, 0), 0)
    XCTAssertTrue(try command("sleep 30").run(timeout: 0.2, cancellation: Cancellation()).timedOut)
  }

  func testProjectRulesSkipLinksAndTruncate() throws {
    try write("AGENTS.md", "Shared rules")
    try FileManager.default.createSymbolicLink(
      atPath: project.appendingPathComponent("CLAUDE.md").path, withDestinationPath: "AGENTS.md")
    XCTAssertEqual(ProjectRules.load(project, preferring: ["CLAUDE.md", "AGENTS.md"])?.name, "AGENTS.md")
    try write("AGENTS.md", String(repeating: "x", count: ProjectRules.limit + 10))
    XCTAssertTrue(ProjectRules.load(project, preferring: ["AGENTS.md"])!.text.contains("truncated"))
    try write("AGENTS.md", " \n")
    XCTAssertNil(ProjectRules.load(project, preferring: ["AGENTS.md"]))
  }
}

final class ReviewDiffTests: XCTestCase {
  func testRowsCarryLineNumbersAndKeepDashes() {
    let rows = DiffRow.parse(
      """
      diff --git a/x b/x
      --- a/x
      +++ b/x
      @@ -3,3 +3,3 @@ func f()
       same
      --- not a header
      +++ also not
       end
      \\ No newline at end of file

      """)
    XCTAssertEqual(rows.map(\.kind), [.hunk, .context, .removed, .added, .context, .note])
    XCTAssertEqual(rows[2].text, "-- not a header")
    XCTAssertEqual(rows.map(\.old), [nil, 3, 4, nil, 5, nil])
    XCTAssertEqual(rows.map(\.new), [nil, 3, nil, 4, 5, nil])
    let message = ReviewComment.message([
      .init(path: "x", row: rows[3], text: "rename\nplease"), .init(path: "x", row: rows[2], text: "keep"),
    ])
    XCTAssertEqual(
      message,
      """
      请根据以下评审意见修改：

      1. `x`，已删除的原第 4 行
         > -- not a header
         keep

      2. `x:4`
         > ++ also not
         rename
         please
      """)
  }
}
