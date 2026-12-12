import XCTest

@testable import LoomCore

final class ChatRetryTests: XCTestCase {
  private var root: URL!
  private var db: Store!
  private var chat: Conversation!
  private let cancelled = Cancellation()

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    db = try Store(root: root.appendingPathComponent("data"))
    // The host will observe cancellation after admission, before launching an agent.
    cancelled.cancel()
    try db.saveAgent(.claude, enabled: true, path: "/usr/bin/true", model: nil)
    chat = try db.create(.chat, project: db.register(root.path).id, agent: .claude)
  }

  override func tearDownWithError() throws {
    db = nil
    try FileManager.default.removeItem(at: root)
  }

  @discardableResult private func seed(
    _ status: String, question: String = "Retry me", answer: String = "partial",
    in conversation: Conversation? = nil
  ) throws -> String {
    let id = UUID().uuidString
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,answer,status) VALUES(?,?,?,?,?,?)",
      [id, (conversation ?? chat).id, UUID().uuidString, question, answer, status])
    return id
  }

  func testRetryableStatesPreserveOriginalAndDeduplicateRequest() throws {
    for status in ["failed", "cancelled", "interrupted", "timedOut"] {
      let original = try seed(status)
      let request = UUID().uuidString
      let before = try db.history(chat.id).count
      let result = try db.send(
        chat.id, question: "Retry me", request: request, access: .ask, cancellation: cancelled,
        retryOf: original)
      XCTAssertEqual(result.status, "cancelled", result.detail)
      XCTAssertNotEqual(result.id, original)
      let duplicate = try db.send(
        chat.id, question: "Retry me", request: request, access: .ask, cancellation: cancelled,
        retryOf: original)
      XCTAssertEqual(duplicate.id, result.id)
      let turns = try db.history(chat.id)
      XCTAssertEqual(turns.count, before + 1)
      XCTAssertEqual(turns[before - 1].id, original)
      XCTAssertEqual(turns[before - 1].status, status)
      XCTAssertEqual(turns[before - 1].answer, "partial")
    }
  }

  func testRetryAdmissionIsAtomicAndVisibleToAnotherClient() throws {
    let original = try seed("failed")
    let request = UUID().uuidString
    let id = chat.id
    let other = try Store(root: db.root)
    XCTAssertThrowsError(
      try db.send(
        id, question: "Retry me", request: request, cancellation: cancelled, retryOf: original,
        onStarted: { _ in throw LoomError("Receipt write failed") }))
    XCTAssertEqual(try other.history(id).map(\.id), [original])

    var observed: String?
    let result = try db.send(
      id, question: "Retry me", request: request, cancellation: cancelled, retryOf: original,
      emit: { [cancelled] event in
        guard event.type == "started" else { return }
        let duplicate = try? other.send(
          id, question: "Retry me", request: request, cancellation: cancelled, retryOf: original)
        observed = duplicate?.id
        XCTAssertEqual(duplicate?.status, "running")
        XCTAssertNil(
          try? other.send(id, question: "Retry me", cancellation: cancelled, retryOf: original))
      })
    XCTAssertEqual(observed, result.id)
    XCTAssertThrowsError(
      try other.send(id, question: "Retry me", cancellation: cancelled, retryOf: original))
    XCTAssertEqual(try db.history(id).map(\.id), [original, result.id])
  }

  func testRetryRejectsWrongConversationQuestionAndStaleOrIneligibleTurn() throws {
    let other = try db.create(.chat, project: chat.project, agent: .claude)
    let foreign = try seed("failed", in: other)
    let stale = try seed("failed")
    let latest = try seed("cancelled")
    for id in [foreign, stale] {
      XCTAssertThrowsError(
        try db.send(chat.id, question: "Retry me", cancellation: cancelled, retryOf: id))
    }
    XCTAssertThrowsError(
      try db.send(chat.id, question: "Retry me ", cancellation: cancelled, retryOf: latest))
    for status in ["completed", "unknown"] {
      let id = try seed(status)
      XCTAssertThrowsError(
        try db.send(chat.id, question: "Retry me", cancellation: cancelled, retryOf: id))
    }
    XCTAssertEqual(try db.history(chat.id).count, 4)
  }

  func testActiveOwnerBlocksRetryAndAbandonedTurnRecovers() throws {
    let other = try Store(root: db.root)
    let stale = try seed("failed")
    let running = try seed("running")
    try withExtendedLifetime(other.lease(chat)) {
      for id in [stale, running] {
        XCTAssertThrowsError(
          try db.send(chat.id, question: "Retry me", cancellation: cancelled, retryOf: id))
      }
      XCTAssertEqual(try db.history(chat.id).last?.status, "running")
    }
    XCTAssertThrowsError(
      try db.send(chat.id, question: "Retry me", cancellation: cancelled, retryOf: stale))
    let result = try db.send(
      chat.id, question: "Retry me", cancellation: cancelled, retryOf: running)
    XCTAssertEqual(result.status, "cancelled")
    XCTAssertEqual(try db.history(chat.id).map(\.status), ["failed", "interrupted", "cancelled"])
    XCTAssertEqual(
      Store.replayPrompt("Retry me", prior: try db.history(chat.id), chatRetry: true), "Retry me")
  }

  func testOnlyRecentCompletedTurnsAreReplayedWithinBudget() throws {
    var expected = [String]()
    for index in 0...8 {
      let question = "\(index)" + String(repeating: "问", count: 1500)
      let answer = String(repeating: "答", count: 2501)
      try seed("completed", question: question, answer: answer)
      if index > 0 {
        expected.append("User: \(question.prefix(1500))\nAssistant: \(answer.prefix(2500))")
      }
    }
    try seed("failed")
    try seed("timedOut")
    let prompt = Store.replayPrompt("Retry me", prior: try db.history(chat.id), chatRetry: true)
    let history = expected.joined(separator: "\n")
    XCTAssertEqual(
      prompt,
      "Selected earlier turns (bounded history):\n\(history)\nCurrent user question:\nRetry me")
  }

  func testResearchRemainsReadOnlyAndRetryable() throws {
    let research = try db.create(.research, project: chat.project, agent: .claude)
    let original = try seed("failed", in: research)
    XCTAssertThrowsError(
      try db.send(
        research.id, question: "Retry me", access: .ask, cancellation: cancelled, retryOf: original)
    )
    let result = try db.send(
      research.id, question: "Retry me", cancellation: cancelled, retryOf: original)
    XCTAssertEqual(result.status, "cancelled", result.detail)
    XCTAssertEqual(try db.history(research.id).map(\.status), ["failed", "cancelled"])
  }
}
