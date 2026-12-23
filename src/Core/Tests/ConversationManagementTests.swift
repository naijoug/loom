import XCTest

@testable import LoomCore

/// Renaming, pinning, archiving, deleting and searching conversations.
final class ConversationManagementTests: XCTestCase {
  private var root: URL!
  private var db: Store!
  private var project: String!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    db = try Store(root: root.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    project = try db.register(root.path).id
  }
  override func tearDownWithError() throws {
    db = nil
    try FileManager.default.removeItem(at: root)
  }
  private func chat(_ title: String) throws -> Conversation {
    try db.create(.chat, project: project, agent: .claude, title: title)
  }
  private func turn(
    _ id: String, in c: Conversation, question: String = "Q", answer: String = "", status: String = "completed"
  ) throws {
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,answer,status) VALUES(?,?,?,?,?,?)",
      [id, c.id, id, question, answer, status])
    try db.startMetrics(id, at: 100)
  }

  func testRenamePinAndArchive() throws {
    let c = try chat("Old")
    XCTAssertEqual(c.pinned, false)
    XCTAssertNil(c.updated)
    XCTAssertEqual(try db.rename(c.id, title: "  New\nname ").title, "New name")
    XCTAssertEqual(try db.statuses().first?.title, "New name")
    XCTAssertThrowsError(try db.rename(c.id, title: " \n"))
    XCTAssertThrowsError(try db.rename(c.id, title: String(repeating: "x", count: 121)))
    XCTAssertThrowsError(try db.rename("missing", title: "x"))

    XCTAssertEqual(try db.mark(c.id, pinned: true).pinned, true)
    // Marks change independently, except that archiving unpins.
    let archived = try db.mark(c.id, archived: true)
    XCTAssertEqual(archived.archived, true)
    XCTAssertEqual(archived.pinned, false)
    XCTAssertEqual(try db.mark(c.id, pinned: true).archived, true)
    XCTAssertEqual(try db.mark(c.id, archived: false).pinned, true)

    try turn("a", in: c)
    XCTAssertEqual(try db.conversation(c.id).updated, 100)
    try db.finishMetrics("a", errorKind: nil, at: 160)
    XCTAssertEqual(try db.conversations(.chat).first?.updated, 160)
  }

  func testDeleteRemovesEveryRecordAndKeepsOthers() throws {
    let c = try chat("Gone"), kept = try chat("Kept")
    for (id, conversation) in [("a", c), ("b", kept)] {
      try turn(id, in: conversation, answer: "text")
      try db.recordTool(id, type: "toolStarted", label: "Read", tool: ToolEvent(id: 1, name: "Read", state: .running, time: 1, identified: true))
      try db.rows("INSERT INTO turn_attempts VALUES(?,NULL,NULL,NULL,0)", [id])
      try db.rows("INSERT INTO approvals VALUES(?,?,'1','p','shell','sent','allow')", ["p" + id, id])
      try db.rows("INSERT INTO citations VALUES(?,'a.swift','1','2',NULL)", [id])
      try db.rows("INSERT INTO checkpoints(turn,store,before) VALUES(?,'/nowhere/x.git','t')", [id])
      try db.markRead(conversation.id, turn: id)
      try db.mark(conversation.id, pinned: true)
    }
    _ = try db.enqueueTurn(c.id, question: "Next", request: "q", access: .ask)
    let folder = db.root.appendingPathComponent("workspaces/" + c.id)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    try db.delete(conversation: c.id)()
    XCTAssertThrowsError(try db.conversation(c.id))
    XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: db.root.path + "/locks/" + c.id))
    XCTAssertEqual(try db.conversations(.chat).map(\.id), [kept.id])
    for table in ["turns", "events", "journal", "turn_event_details", "turn_attempts", "approvals",
      "citations", "checkpoints", "turn_metrics", "reads", "conversation_meta"] {
      let rows = try db.rows("SELECT * FROM \(table)")
      XCTAssertFalse(rows.isEmpty, table)
      XCTAssertFalse(rows.contains { $0.contains(c.id) || $0.contains("a") }, table)
    }
    XCTAssertTrue(try db.rows("SELECT 1 FROM queued_turns").isEmpty)
    XCTAssertTrue(try db.rows("PRAGMA foreign_key_check").isEmpty)
    XCTAssertEqual(try db.history(kept.id).count, 1)
  }

  func testDeleteRefusesRunningAndBotConversations() throws {
    let c = try chat("Busy")
    try withExtendedLifetime(try db.lease(c)) {
      XCTAssertThrowsError(try db.delete(conversation: c.id))
    }
    XCTAssertNoThrow(try db.delete(conversation: c.id))
    let bot = try XCTUnwrap(try db.openBot("loom").conversation)
    XCTAssertThrowsError(try db.delete(conversation: bot))
    XCTAssertThrowsError(try db.mark(bot, archived: true))
    XCTAssertNoThrow(try db.conversation(bot))
  }

  func testDeletedSnapshotsLeaveOtherRefs() throws {
    guard let git = Git.shared, let checkpoints = Checkpoints(root: db.root) else { throw XCTSkip("no git") }
    try git.run(["init", "--quiet", root.path], cwd: nil)
    try "1".write(to: root.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
    // The profile sits inside this project; keep it out of the snapshot.
    try "data/\n".write(to: root.appendingPathComponent(".gitignore"), atomically: true, encoding: .utf8)
    let store = try XCTUnwrap(checkpoints.store(for: root))
    for run in ["x", "y"] {
      _ = try checkpoints.snapshot(project: root, store: store, ref: run + "/before")
    }
    checkpoints.forget([(run: "x", store: store.path)])
    let refs = String(
      decoding: try git.run(["for-each-ref", "--format=%(refname)"], cwd: nil, env: ["GIT_DIR": store.path]),
      as: UTF8.self)
    XCTAssertEqual(refs, "refs/loom/y/before\n")
  }

  func testSearchTitlesQuestionsAndAnswers() throws {
    let a = try chat("Fix the parser"), b = try chat("Notes"), r = try db.create(
      .research, project: nil, agent: .claude, title: "Limits")
    try turn("a1", in: a, question: "Why does 解析器 fail?", answer: "Because of 100% CPU")
    try turn("b1", in: b, question: "Other", answer: "first PARSER mention")
    try turn("b2", in: b, question: "Again", answer: String(repeating: "word ", count: 40) + "the parser\nis slow")
    try turn("r1", in: r, answer: "The parser has a limit")

    let hits = try db.search("parser")
    XCTAssertEqual(hits.map(\.conversation), [r.id, b.id, a.id])
    XCTAssertEqual(hits[1].turn, "b2")
    XCTAssertEqual(hits[1].field, .answer)
    XCTAssertTrue(hits[1].snippet.hasPrefix("…"))
    XCTAssertTrue(hits[1].snippet.hasSuffix("the parser is slow"), hits[1].snippet)
    XCTAssertEqual(hits[2].field, .title)
    XCTAssertNil(hits[2].turn)

    XCTAssertEqual(try db.search("解析器").first?.field, .question)
    XCTAssertEqual(try db.search("parser", kind: .research).map(\.conversation), [r.id])
    // LIKE wildcards are plain text.
    XCTAssertEqual(try db.search("0%").map(\.conversation), [a.id])
    XCTAssertTrue(try db.search("p_rser").isEmpty)
    XCTAssertTrue(try db.search("  ").isEmpty)
    try db.mark(b.id, archived: true)
    XCTAssertEqual(try db.search("slow").first?.archived, true)
  }
}
