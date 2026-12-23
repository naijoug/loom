import XCTest
@testable import LoomCore

final class TurnChangesTests: XCTestCase {
  private let conversation = Conversation(
    id: "chat", title: "test", kind: .chat, project: nil, agent: .claude, model: nil, native: nil)

  func testCommandDisplayUnwrapsShellAndHidesSecrets() {
    let root = URL(fileURLWithPath: "/tmp/demo")
    XCTAssertEqual(ToolRecorder.displayCommand(#"/bin/zsh -lc "rg -n TODO src""#, root: root),
      "rg -n TODO src")
    XCTAssertEqual(ToolRecorder.displayCommand(#"/bin/zsh -lc 'cat /private/tmp/demo/a.txt'"#, root: root),
      "cat a.txt")
    XCTAssertEqual(ToolRecorder.displayCommand("swift test | tail -5", root: root),
      "swift test | tail -5")
    XCTAssertEqual(ToolRecorder.displayCommand("cat <<EOF > a\nbody\nEOF", root: root), "cat …")
    XCTAssertEqual(ToolRecorder.displayCommand("curl -H token=abc https://x", root: root), "curl …")
    XCTAssertEqual(ToolRecorder.displayCommand("cat ../../etc/hosts", root: root), "cat …")
    XCTAssertEqual(ToolRecorder.displayCommand("cat /Users/me/.codex/RTK.md", root: root), "cat …")
    XCTAssertEqual(ToolRecorder.displayCommand(#"printf '%s\n' 'done' >> hello.txt"#, root: root),
      #"printf '%s\n' 'done' >> hello.txt"#)
    XCTAssertEqual(
      ToolRecorder.displayCommand("sed -n 1,80p Sources/LoomCore/Timeline/ToolEvent.swift", root: root),
      "sed -n 1,80p Sources/LoomCore/Timeline/ToolEvent.swift")
    XCTAssertEqual(
      ToolRecorder.displayCommand("echo QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWZn", root: root), "echo …")
  }

  func testCodexCommandActionsNameReads() {
    var recorder = ToolRecorder()
    let item: JSON = [
      "id": "1", "command": "/bin/zsh -lc 'sed -n 1,20p README.md'", "exitCode": 0,
      "status": "completed",
      "commandActions": [["type": "read", "command": "sed -n 1,20p README.md", "name": "README.md",
        "path": "/tmp/demo/README.md"]],
    ]
    let event = recorder.record(.codex(item, type: "commandExecution", completed: true),
      root: URL(fileURLWithPath: "/tmp/demo")).event
    XCTAssertEqual(event.name, "read")
    XCTAssertEqual(event.target, "sed -n 1,20p README.md")
  }

  func testClaudeSearchShowsPattern() {
    var recorder = ToolRecorder()
    let root = URL(fileURLWithPath: "/tmp/demo")
    let glob = recorder.record(.claude(["id": "g", "name": "Glob", "input": ["pattern": "**/*.py"]],
      result: false), root: root).event
    XCTAssertEqual(glob.target, "glob **/*.py")
    let grep = recorder.record(.claude(["id": "r", "name": "Grep",
      "input": ["pattern": "def slugify", "path": "/tmp/demo/utils"]], result: false), root: root).event
    XCTAssertEqual(grep.target, "grep def slugify utils")
  }

  func testSessionAllowanceSkipsLaterPrompts() throws {
    let broker = PermissionBroker()
    var delivered = [Bool]()
    var states = [String]()
    let channel = TurnPermissions(
      run: "r", conversation: conversation, broker: broker, cancellation: Cancellation(),
      deadline: ProcessInfo.processInfo.systemUptime + 20
    ) { _, state, _ in states.append(state) }
    let command = #"{"command":"swift test","cwd":"."}"#
    try channel.request(key: "a", tool: "command", detail: command) { delivered.append($0) }
    let first = try XCTUnwrap(broker.pending.first)
    XCTAssertEqual(first.sessionScope, .command("swift test"))
    XCTAssertEqual(broker.answer(first, allow: true, remember: true), .accepted)
    try channel.pump()
    try channel.request(key: "b", tool: "command", detail: command) { delivered.append($0) }
    XCTAssertTrue(broker.pending.isEmpty)
    try channel.request(key: "c", tool: "command", detail: #"{"command":"rm -rf build"}"#) {
      delivered.append($0)
    }
    XCTAssertEqual(broker.pending.count, 1)
    XCTAssertEqual(delivered, [true, true])
    // Denying never creates an allowance.
    let other = try XCTUnwrap(broker.pending.first)
    XCTAssertEqual(broker.answer(other, allow: false, remember: true), .accepted)
    XCTAssertEqual(broker.sessionRules("chat"), [.command("swift test")])
    try channel.pump()
    try channel.finish()
  }

  func testCheckpointRecordsTurnChanges() throws {
    guard let git = Git.shared else { throw XCTSkip("git unavailable") }
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let project = base.appendingPathComponent("project")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try "one\ntwo\n".write(to: project.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
    try "gone\n".write(to: project.appendingPathComponent("old.txt"), atomically: true, encoding: .utf8)
    try "ignored.log\n".write(to: project.appendingPathComponent(".gitignore"), atomically: true, encoding: .utf8)
    try git.run(["init", "-q"], cwd: project)
    try git.run(["add", "."], cwd: project)
    try git.run(["-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-qm", "init"],
      cwd: project)
    let userIndex = try Data(contentsOf: project.appendingPathComponent(".git/index"))

    let db = try Store(root: base.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    let registered = try db.register(project.path)
    let chat = try db.create(.chat, project: registered.id, agent: .claude)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t',?,'t','q','running')",
      [chat.id])
    XCTAssertNil(db.beginCheckpoint("t", conversation: chat, directory: project))
    try "one\n2\nthree\n".write(to: project.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
    try "new\n".write(to: project.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
    try "noise\n".write(to: project.appendingPathComponent("ignored.log"), atomically: true, encoding: .utf8)
    try FileManager.default.removeItem(at: project.appendingPathComponent("old.txt"))
    XCTAssertNil(db.finishCheckpoint("t", conversation: chat, directory: project))

    let changes = try db.turnChanges("t")
    XCTAssertEqual(changes.files.map(\.path), ["a.txt", "b.txt", "old.txt"])
    XCTAssertEqual(changes.files.map(\.status), ["modified", "added", "deleted"])
    XCTAssertEqual(changes.files[0].additions, 2)
    XCTAssertEqual(changes.files[0].deletions, 1)
    let patch = try XCTUnwrap(db.turnChanges("t", path: "a.txt").patch)
    XCTAssertTrue(patch.contains("+three"))
    let turn = try XCTUnwrap(db.history(chat.id).first)
    XCTAssertEqual(turn.changes, ChangeSummary(files: 3, additions: 3, deletions: 2, overlap: false, undone: 0))
    // The user's repository is only read.
    XCTAssertEqual(try Data(contentsOf: project.appendingPathComponent(".git/index")), userIndex)
    let refs = try git.run(["for-each-ref"], cwd: project)
    XCTAssertFalse(String(decoding: refs, as: UTF8.self).contains("loom"))
  }
}
