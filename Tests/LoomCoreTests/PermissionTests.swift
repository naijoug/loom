import Foundation
import XCTest

@testable import LoomCore

final class PermissionTests: XCTestCase {
  private let c = Conversation(
    id: "chat", title: "test", kind: .chat, project: nil, agent: .codex, model: nil, native: nil)
  func testFirstDecisionWinsAcrossClientsAndOldAttemptExpires() throws {
    let broker = PermissionBroker()
    let token = Cancellation()
    var states = [String]()
    var delivered = [Bool]()
    let channel = TurnPermissions(
      run: "r", conversation: c, broker: broker, cancellation: token,
      deadline: ProcessInfo.processInfo.systemUptime + 20
    ) { _, state, _ in states.append(state) }
    try channel.request(key: "same", tool: "Edit", detail: "fixture") { delivered.append($0) }
    let request = try XCTUnwrap(broker.pending.first)
    let results = SynchronizedAnswers()
    DispatchQueue.concurrentPerform(iterations: 2) { idx in
      results.add(broker.answer(request, allow: idx == 0))
    }
    XCTAssertEqual(results.values.filter { $0 == .accepted }.count, 1)
    XCTAssertEqual(results.values.filter { $0 == .conflict }.count, 1)
    let winner = try XCTUnwrap(broker.decision(for: request))
    XCTAssertEqual(broker.answer(request, allow: winner), .alreadyAnswered)
    try channel.pump()
    try channel.request(key: "same", tool: "Edit", detail: "fixture") { _ in
      XCTFail("duplicate delivery")
    }
    XCTAssertEqual(delivered, [winner])
    XCTAssertEqual(states, ["requested", "decided", "deliveryUnknown", "delivered"])
    try channel.finish()
    XCTAssertEqual(broker.answer(request, allow: true), .expired)
    let other = TurnPermissions(
      run: "r", conversation: c, broker: broker, cancellation: token,
      deadline: ProcessInfo.processInfo.systemUptime + 10
    ) { _, _, _ in }
    try other.request(key: "same", tool: "Edit", detail: "fixture") { _ in }
    XCTAssertEqual(other.answer(request, allow: true), .expired)
    try other.withdraw(key: "same")
    XCTAssertTrue(broker.pending.isEmpty)
    try other.finish()
  }

  func testApprovalExpiryAndUnknownDelivery() throws {
    let broker = PermissionBroker()
    var delivered = [Bool]()
    var states = [String]()
    let expired = TurnPermissions(
      run: "expired", conversation: c, broker: broker, cancellation: Cancellation(), deadline: 0
    ) { _, s, _ in states.append(s) }
    try expired.request(key: "x", tool: "command", detail: "test") { delivered.append($0) }
    XCTAssertTrue(broker.pending.isEmpty)
    XCTAssertEqual(delivered, [false])
    let uncertain = TurnPermissions(
      run: "unknown", conversation: c, broker: broker, cancellation: Cancellation(),
      deadline: ProcessInfo.processInfo.systemUptime + 10
    ) { _, s, _ in states.append(s) }
    try uncertain.request(key: "x", tool: "command", detail: "test") { _ in throw Stop.disconnected
    }
    let r = try XCTUnwrap(broker.pending.first)
    XCTAssertEqual(broker.answer(r, allow: true), .accepted)
    XCTAssertThrowsError(try uncertain.pump())
    try uncertain.finish()
    XCTAssertEqual(states.last, "deliveryUnknown")
    XCTAssertEqual(broker.answer(r, allow: true), .expired)
  }

  func testAbandonedRunExpiresPendingAndPreservesUnknownDelivery() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let db = try Store(root: root)
    let c = try db.create(.research, project: nil, agent: .claude)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('run',?,'req','Q','running')",
      [c.id])
    for state in ["requested", "decided", "deliveryUnknown"] {
      try db.rows(
        "INSERT INTO approvals VALUES(?, 'run','attempt',?,'test',?,NULL)", [state, state, state])
    }
    XCTAssertEqual(try db.history(c.id).last?.status, "interrupted")
    XCTAssertEqual(
      try db.rows("SELECT delivery FROM approvals ORDER BY rowid").compactMap { $0[0] },
      ["expired", "expired", "deliveryUnknown"])
  }

  func testPendingTimeoutAndWithdrawNeverApprove() throws {
    let broker = PermissionBroker()
    let channel = TurnPermissions(
      run: "r", conversation: c, broker: broker, cancellation: Cancellation(),
      deadline: ProcessInfo.processInfo.systemUptime + 0.1
    ) { _, _, _ in }
    var replies = [Bool]()
    try channel.request(key: "timeout", tool: "Write", detail: "one") { replies.append($0) }
    let old = try XCTUnwrap(broker.pending.first)
    try channel.request(key: "withdraw", tool: "Write", detail: "two") { _ in
      XCTFail("withdrawn request answered")
    }
    let withdrawn = try XCTUnwrap(broker.pending.last)
    try channel.withdraw(key: "withdraw")
    XCTAssertEqual(broker.answer(withdrawn, allow: true), .expired)
    Thread.sleep(forTimeInterval: 0.13)
    XCTAssertEqual(broker.answer(old, allow: true), .expired)
    try channel.pump()
    XCTAssertEqual(replies, [false])
    try channel.finish()
  }

  func testIdleTimerReleasesSession() {
    let runtime = AgentRuntime(idleSeconds: 0.05)
    let session = RuntimeSession()
    weak var released: RuntimeSession?
    do {
      let old = RuntimeSession()
      released = old
      runtime.park(old, id: "one", configuration: Data(), run: "r")
    }
    runtime.park(session, id: "two", configuration: Data(), run: "s")
    for _ in 0..<60 where released != nil { Thread.sleep(forTimeInterval: 0.01) }
    XCTAssertNil(released)
  }
}

private final class SynchronizedAnswers: @unchecked Sendable {
  private let lock = NSLock()
  private var storage = [PermissionAnswer]()
  var values: [PermissionAnswer] { lock.withLock { storage } }
  func add(_ answer: PermissionAnswer) { lock.withLock { storage.append(answer) } }
}
