import XCTest
@testable import LoomCore

final class TimelineTests: XCTestCase {
  private var root: URL!
  private var db: Store!
  private var chat: String!
  private var project: String!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    db = try Store(root: root, databaseName: "runtime.sqlite")
    project = try db.register(root.path).id
    chat = try db.create(.chat, project: project, agent: .claude).id
  }

  override func tearDownWithError() throws {
    db = nil
    try FileManager.default.removeItem(at: root)
  }

  private func seed(_ id: String, answer: String = "", status: String = "running") throws {
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,answer,status) VALUES(?,?,?,'q',?,?)",
      [id, chat, id, answer, status])
  }

  func testOrderedProjectionAndResumeAcrossPages() throws {
    try seed("r")
    var recorder = ToolRecorder()
    func tool(_ key: String, code: Int? = nil) throws {
      var item: JSON = ["id": key, "command": "swift test"]
      if let code { item["exitCode"] = code }
      let u = ToolUpdate.codex(item, type: "commandExecution", completed: code != nil)
      let recorded = recorder.record(u, root: root)
      try db.recordTool("r", type: code == nil ? "toolStarted" : "toolFinished",
        label: recorded.label, tool: recorded.event)
    }
    func text(_ s: String) throws {
      try db.rows("UPDATE turns SET answer=answer||? WHERE id='r'", [s])
      try db.rows("INSERT INTO journal SELECT 'r',IFNULL(MAX(seq),0)+1,'textDelta',? FROM journal", [s])
    }
    try text("先看文件\n")
    try tool("first")
    var live = try db.snapshot("r")
    XCTAssertEqual(live.highSeq, 2)
    try text("开始验证 🧪")
    try tool("second")
    try tool("second", code: 1)
    try tool("second", code: 1)
    try tool("first", code: 0)
    for _ in 0..<70 { try text("。") }
    try tool("orphan")
    try db.rows("INSERT INTO events VALUES('r','approval','ask · Edit · requested')")
    try db.rows("INSERT INTO events VALUES('r','approval','ask · Edit · delivered · allow')")
    let a = try db.eventPage("r", after: 2, details: true)
    XCTAssertEqual(a.events.count, 64)
    XCTAssertThrowsError(try live.apply(Array(a.events.dropFirst())))
    try live.apply(a.events)
    try live.apply(a.events)
    try live.apply(db.eventPage("r", after: live.highSeq, details: true).events)
    XCTAssertEqual(live.highSeq, 80)
    XCTAssertEqual(live.tools.map(\.state), [.succeeded, .failed, .running])
    XCTAssertEqual(live.tools.map(\.exitCode), [0, 1, nil])
    XCTAssertEqual(live.markers.last?.notice, "已允许")
    XCTAssertEqual(live.blocks.prefix(4).map(\.id), [0, 2, -2, 4])
    XCTAssertTrue(try db.eventPage("r", after: 0).events.allSatisfy { $0.tool == nil })
    try db.rows("UPDATE turns SET status='interrupted' WHERE id='r'")
    let saved = try db.snapshot("r")
    XCTAssertEqual(saved.tools.last?.state, .missing)
    XCTAssertEqual(saved.blocks.compactMap(\.text).joined(), live.turn.answer)
    XCTAssertEqual(saved.turn.answer, live.turn.answer)
    XCTAssertEqual(saved.turn.tools, live.turn.tools)
    XCTAssertEqual(saved.highSeq, 81)
    XCTAssertEqual(ToolActivitySummary(saved).count, 3)
    try db.rows("UPDATE turn_event_details SET version=99 WHERE run='r' AND seq=2")
    let fallback = try db.snapshot("r")
    XCTAssertTrue(fallback.legacy)
    XCTAssertEqual(fallback.blocks.first?.text, saved.turn.answer)
    XCTAssertEqual(fallback.turn.tools, saved.turn.tools)
  }

  func testApprovalNotices() throws {
    try seed("r")
    func record(_ key: String, _ state: String) throws {
      try db.rows("INSERT INTO events VALUES('r','approval',?)", ["\(key) · Edit · \(state)"])
    }
    try record("allowed", "requested")
    try record("allowed", "delivered · allow")
    try record("denied", "delivered · deny")
    try record("unknownAllow", "deliveryUnknown · allow")
    try record("unknownDeny", "deliveryUnknown · deny")
    try record("unanswered", "requested")
    try record("unanswered", "expired")
    try record("answered", "decided · allow")
    try record("answered", "expired")
    try record("pending", "requested")

    let results = ["已允许", "已拒绝", "允许 · 送达待确认", "拒绝 · 送达待确认",
      "审批未处理，已失效", "审批已失效，决定未送达"]
    let live = try db.snapshot("r")
    XCTAssertEqual(live.markers.compactMap(\.notice), results + ["审批 · 等待审批"])
    try db.rows("UPDATE turns SET status='interrupted' WHERE id='r'")
    let saved = try db.snapshot("r")
    XCTAssertEqual(saved.markers.compactMap(\.notice), results + ["审批未处理，已失效"])
  }

  func testStorageRollbackAndMigratedSnapshot() throws {
    try seed("r", answer: "旧正文", status: "completed")
    try db.rows("INSERT INTO journal VALUES('r',1,'snapshot','')")
    var recorder = ToolRecorder()
    let x = recorder.record(ToolUpdate(key: "t", name: "Read", state: .running), root: root)
    XCTAssertThrowsError(try db.transaction {
      try db.recordTool("r", type: "toolStarted", label: x.label, tool: x.event)
      throw LoomError("rollback")
    })
    XCTAssertEqual(try db.snapshot("r").highSeq, 1)
    XCTAssertTrue(try db.rows("SELECT * FROM turn_event_details").isEmpty)
    XCTAssertTrue(try db.snapshot("r").legacy)
    XCTAssertEqual(try db.eventPage("r", after: 0).snapshot?.answer, "旧正文")
    try db.rows("DROP TABLE turn_event_details")
    let reopened = try Store(root: root, databaseName: "runtime.sqlite")
    XCTAssertEqual(try reopened.snapshot("r").turn.answer, "旧正文")
    try reopened.rows("INSERT INTO journal VALUES('r',3,'textDelta','partial')")
    let damaged = try reopened.snapshot("r")
    XCTAssertTrue(damaged.legacy)
    XCTAssertEqual(damaged.highSeq, 3)
    XCTAssertEqual(damaged.turn.answer, "旧正文")
  }

  func testRecentBoundaryAndWholeConversationUsage() throws {
    try db.transaction {
      for i in 0..<200 {
        let id = String(i)
        try seed(id, answer: String(repeating: "text", count: 1024), status: "completed")
        try db.startMetrics(id, at: 1)
        try db.recordUsage(id, TurnUsage(input: 10, output: 20, context: i, contextWindow: 300))
        try db.finishMetrics(id, errorKind: nil, at: 2)
      }
    }
    let other = try db.create(.chat, project: project, agent: .claude)
    XCTAssertThrowsError(try db.recent(other.id, before: "9"))
    XCTAssertThrowsError(try db.recent(chat, before: nil, limit: 0))
    var page = try db.recent(chat, before: nil)
    XCTAssertEqual(page.snapshots.map(\.turn.id), (192...199).map(String.init))
    XCTAssertEqual(page.earlier?.usage.context, 191)
    XCTAssertEqual(page.earlier?.duration, 192)
    try seed("new", status: "completed")
    var ids = [String]()
    while true {
      ids.insert(contentsOf: page.snapshots.map(\.turn.id), at: 0)
      XCTAssertEqual((page.earlier?.usage.input ?? 0) + ids.count * 10, 2000)
      guard let before = page.older else { break }
      page = try db.recent(chat, before: before)
    }
    XCTAssertEqual(ids, (0..<200).map(String.init))
    XCTAssertEqual(try db.history(chat).count, 201)
  }

  func testEscapedAnswerAndChunkBoundaries() throws {
    let answer = String(repeating: "\u{0001}", count: 1_450_000) + "问题 🧪"
    try seed("large", answer: answer, status: "completed")
    try db.rows("INSERT INTO journal VALUES('large',1,'textDelta',?)", [answer])
    let page = try db.recent(chat, before: nil)
    XCTAssertEqual(page.oversized, "large")
    let snapshot = try db.snapshot("large")
    var bytes = Data()
    let first = try SnapshotResponse(snapshot, offset: 0)
    let length = try XCTUnwrap(first.length)
    while bytes.count < length {
      let response = try SnapshotResponse(snapshot, offset: bytes.count)
      XCTAssertEqual(first.hash, response.hash)
      XCTAssertLessThan(try JSONEncoder().encode(response).count, wireLimit)
      bytes.append(try XCTUnwrap(response.chunk))
    }
    let restored = try JSONDecoder().decode(TurnSnapshot.self, from: bytes)
    XCTAssertEqual(restored.turn.answer, answer)
    XCTAssertThrowsError(try SnapshotResponse(snapshot, offset: length))
  }

  func testSanitizedAdaptersAndBudgets() throws {
    var recorder = ToolRecorder()
    let command = ToolUpdate.claude(["id": "id", "name": "Bash",
      "input": ["command": "swift test", "env": ["SECRET": "hidden"]]], result: false)
    var call = recorder.record(command, root: root).event
    let result = ToolUpdate.claude(["tool_use_id": "id", "content": "Tests passed"], result: true)
    call.merge(recorder.record(result, root: root).event)
    XCTAssertEqual(call.name, "Bash")
    XCTAssertEqual(call.target, "swift test")
    XCTAssertEqual(call.output, "Tests passed")
    let previous = call.id
    recorder.newAttempt()
    XCTAssertNotEqual(recorder.record(command, root: root).event.id, previous)
    var acp = recorder.record(.acp(["status":"in_progress"], key: "a", name: "Read"), root: root).event
    acp.merge(recorder.record(.acp(["status":"failed"], key: "a", name: "Read file"), root: root).event)
    XCTAssertEqual(acp.name, "Read file")
    XCTAssertEqual(acp.state, .failed)
    let single = ToolUpdate.openCode(["tool": "read", "state": ["input": ["filePath": "src/main.swift"]]])
    let unknown = recorder.record(single, root: root).event
    XCTAssertFalse(unknown.identified)
    XCTAssertEqual(unknown.state, .unknown)
    XCTAssertNotEqual(unknown.id, recorder.record(single, root: root).event.id)
    let file = ToolUpdate.codex(["changes": [["path": root.path + "/test.swift",
      "diff":"--- old\n+++ new\n+one\n-two\n+secret=hidden"]]], type: "fileChange", completed: true)
    let changed = recorder.record(file, root: root).event
    XCTAssertEqual(changed.changes, "1 个文件 · +2 −1")
    XCTAssertEqual(changed.target, "test.swift")
    let unsafe = ToolUpdate(key: "token=hidden", name: "Read .env", state: .failed,
      command: "git -c token=hidden", output: "Authorization: Bearer hidden")
    let value = recorder.record(unsafe, root: root)
    XCTAssertFalse(value.label.contains("hidden"))
    XCTAssertFalse(String(decoding: try JSONEncoder().encode(value.event), as: UTF8.self).contains("hidden"))
    var bytes = 0
    for i in 0..<100 {
      let u = ToolUpdate(key: "k\(i)", name: "Read", state: .running,
        path: String(repeating: "好", count: 1300))
      for _ in 0..<2 {
        let e = recorder.record(u, root: root).event
        bytes += e.target?.utf8.count ?? 0
        XCTAssertFalse(e.target?.contains("�") == true)
      }
    }
    XCTAssertLessThanOrEqual(bytes, 262144)
    XCTAssertGreaterThan(bytes, 250000)
  }

  func testTerminalLinesNameTheTargetOnce() throws {
    try seed("r")
    var recorder = ToolRecorder()
    func tool(_ key: String, _ command: String, code: Int? = nil) throws {
      var item: JSON = ["id": key, "command": command]
      if let code { item["exitCode"] = code }
      let u = ToolUpdate.codex(item, type: "commandExecution", completed: code != nil)
      let recorded = recorder.record(u, root: root)
      try db.recordTool("r", type: code == nil ? "toolStarted" : "toolFinished",
        label: recorded.label, tool: recorded.event)
    }
    try tool("a", "swift build")
    try tool("b", "swift test")
    try tool("a", "swift build", code: 0)
    try tool("b", "swift test", code: 1)
    try db.rows("INSERT INTO events VALUES('r','steer','later')")
    var lines = RunEventLines()
    XCTAssertEqual(try db.diagnostics("r").compactMap { lines.line($0) }, [
      "[run] swift build", "[run] swift test",
      "[run] swift test → failed (exit 1)", "[steer] later",
    ])
    var event = RunEvent("toolStarted", "r", "Bash")
    event.tool = recorder.record(
      .codex(["id": "c", "command": "swift test"], type: "Bash", completed: false), root: root).event
    event.tool?.target = "swift test"
    XCTAssertEqual(lines.line(event), "[run] swift test")
    // Runs recorded before details existed keep the plain label.
    XCTAssertEqual(lines.line(RunEvent("toolStarted", "r", "read · …")), "[toolStarted] read · …")
  }

  func testWebSearchNamesTheQueryOrThePage() {
    var recorder = ToolRecorder()
    func target(_ item: JSON) -> [String?] {
      let event = recorder.record(.codex(item, type: "webSearch", completed: true), root: root).event
      return [event.name, event.target]
    }
    XCTAssertEqual(target(["query": "swift markdown 表格"]), ["webSearch", "swift markdown 表格"])
    XCTAssertEqual(
      target(["query": "", "action": ["type": "search", "queries": ["a b", "c"]]]), ["webSearch", "a b"])
    XCTAssertEqual(
      target(["query": "x", "action": ["type": "openPage", "url": "https://github.com/a/b?user=me#x"]]),
      ["fetch", "github.com/a/b"])
    XCTAssertEqual(
      target(["action": ["type": "openPage", "url": "https://example.com/reset-password/1"]]),
      ["fetch", "example.com"])
    XCTAssertEqual(target(["query": ""]), ["webSearch", nil])
  }
}
