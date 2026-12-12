import XCTest

@testable import LoomCore

final class ChatModelTests: XCTestCase {
  func testAdmissionRollbackIsolationAndDefaults() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let db = try Store(root: root.appendingPathComponent("data"))
    let project = try db.register(root.path).id
    try db.saveAgent(.claude, enabled: true, path: "/usr/bin/true", model: "sonnet")
    let a = try db.create(.chat, project: project, agent: .claude)
    let b = try db.create(.chat, project: project, agent: .claude)
    let research = try db.create(.research, project: project, agent: .claude)
    let cancel = Cancellation()
    cancel.cancel()
    let change = ChatModelChange(expected: "sonnet", target: "opus")
    try db.rows("UPDATE conversations SET native='old' WHERE id=?", [a.id])
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('old',?,'old','Q','failed')",
      [a.id])
    XCTAssertThrowsError(try db.send(research.id, question: "Q", cancellation: cancel, modelChange: change))
    for bad in ["", "bad model", "-option", String(repeating: "a", count: 161)] {
      XCTAssertThrowsError(try db.send(
        a.id, question: "Q", cancellation: cancel,
        modelChange: ChatModelChange(expected: "sonnet", target: bad)))
    }
    XCTAssertThrowsError(try db.send(
      a.id, question: "Q", cancellation: cancel, retryOf: "old", modelChange: change,
      onStarted: { _ in throw LoomError("receipt failed") }))
    XCTAssertEqual(try db.conversation(a.id).model, "sonnet")
    XCTAssertEqual(try db.conversation(a.id).native, "old")
    XCTAssertEqual(try db.history(a.id).count, 1)
    XCTAssertNil(try db.history(a.id).first?.attempt)
    XCTAssertTrue(try db.rows("SELECT * FROM turn_attempts").isEmpty)

    let retry = try db.send(
      a.id, question: "Q", cancellation: cancel, retryOf: "old", modelChange: change)
    XCTAssertEqual(retry.attempt?.retryOf, "old")
    XCTAssertEqual(retry.attempt?.requestedModel, "opus")
    XCTAssertEqual(retry.attempt?.modelChanged, true)
    XCTAssertEqual(try db.conversation(a.id).model, "opus")
    XCTAssertNil(try db.conversation(a.id).native)
    XCTAssertEqual(try db.conversation(b.id).model, "sonnet")
    XCTAssertEqual(try db.agentSettings(.claude).model, "sonnet")
    XCTAssertThrowsError(try db.send(a.id, question: "stale", cancellation: cancel, modelChange: change))
    XCTAssertEqual(try db.history(a.id).count, 2)

    try db.saveAgent(.claude, enabled: true, path: "/usr/bin/true", model: "haiku")
    let keep = try db.send(a.id, question: "keep", cancellation: cancel)
    XCTAssertEqual(keep.attempt?.requestedModel, "opus")
    XCTAssertEqual(keep.attempt?.modelChanged, false)
    let restore = try db.send(
      a.id, question: "default", cancellation: cancel,
      modelChange: ChatModelChange(expected: "opus", target: nil))
    XCTAssertEqual(restore.attempt?.requestedModel, "haiku")
    try db.saveAgent(.claude, enabled: true, path: "/usr/bin/true", model: nil)
    let automatic = try db.send(
      a.id, question: "automatic", cancellation: cancel,
      modelChange: ChatModelChange(expected: "haiku", target: nil))
    XCTAssertNil(automatic.attempt?.requestedModel)
    XCTAssertNil(try db.conversation(a.id).model)
    let reopened = try Store(root: db.root)
    let turns = try reopened.history(a.id)
    XCTAssertNil(turns[0].attempt)
    XCTAssertEqual(turns[1].attempt?.requestedModel, "opus")
    XCTAssertEqual(turns.last?.attempt?.modelChanged, true)
  }

  func testUnsupportedACPChangeAndLegacyHistory() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let db = try Store(root: root)
    let chat = Conversation(
      id: "chat", title: "", kind: .chat, project: nil, agent: .acp("custom"), model: nil, native: nil)
    XCTAssertThrowsError(try db.applying(
      ChatModelChange(expected: nil, target: "other"), to: chat, defaultModel: nil))
    let json = """
      {"id":"r","question":"q","request":"1","answer":"a","status":"completed","detail":"","tools":[]}
      """
    XCTAssertNil(try JSONDecoder().decode(Turn.self, from: Data(json.utf8)).attempt)
  }

  func testChangeWireRequiresBothFields() throws {
    XCTAssertNil(try ChatModelChange.parse([:]))
    XCTAssertThrowsError(try ChatModelChange.parse(["nextModel": "opus"]))
    XCTAssertThrowsError(try ChatModelChange.parse(["expectedModel": "opus"]))
    XCTAssertEqual(try ChatModelChange.parse(["expectedModel": "", "nextModel": "opus"]),
      ChatModelChange(expected: nil, target: "opus"))
    XCTAssertEqual(try ChatModelChange.parse(["expectedModel": "opus", "nextModel": ""]),
      ChatModelChange(expected: "opus", target: nil))
  }
}
