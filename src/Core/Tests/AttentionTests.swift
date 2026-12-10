import XCTest

@testable import LoomCore

final class AttentionTests: XCTestCase {
  var root: URL!
  var db: Store!
  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    db = try Store(root: root.appendingPathComponent("data"))
  }
  override func tearDownWithError() throws {
    db = nil
    try FileManager.default.removeItem(at: root)
  }
  private func turn(_ id: String, in c: Conversation, status: String) throws {
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES(?,?,?,'Q',?)",
      [id, c.id, id, status])
  }
  private func status(_ c: Conversation, pending: [PermissionRequest] = []) throws -> Attention? {
    try db.statuses(pending: pending).first { $0.id == c.id }?.attention
  }

  func testPriorityOrder() {
    XCTAssertEqual(Attention.derive(status: "running", unseen: true, approvals: 1), .approval)
    XCTAssertEqual(Attention.derive(status: "running", unseen: true, approvals: 0), .running)
    XCTAssertEqual(Attention.derive(status: "timedOut", unseen: true, approvals: 0), .failed)
    XCTAssertEqual(Attention.derive(status: "completed", unseen: true, approvals: 0), .unread)
    XCTAssertEqual(Attention.derive(status: "completed", unseen: false, approvals: 0), .idle)
    XCTAssertEqual(Attention.derive(status: "cancelled", unseen: true, approvals: 0), .idle)
    XCTAssertEqual(Attention.derive(status: nil, unseen: false, approvals: 0), .idle)
    XCTAssertEqual(Attention.allCases.sorted(), [.approval, .failed, .running, .unread, .idle])
  }

  func testStatusesFollowTurnsReadsAndApprovals() throws {
    let p = try db.register(root.path)
    let c = try db.create(.chat, project: p.id, agent: .codex)
    let research = try db.create(.research, project: nil, agent: .claude)
    XCTAssertEqual(try status(c), .idle)
    XCTAssertEqual(try db.statuses(.research).map(\.id), [research.id])
    XCTAssertEqual(try db.statuses().map(\.id), [research.id, c.id])

    try withExtendedLifetime(try db.lease(c)) {
      try turn("a", in: c, status: "running")
      XCTAssertEqual(try status(c), .running)
      // A running turn is never recorded as read, so its ending stays visible.
      try db.markRead(c.id, turn: "a")
      let request = PermissionRequest(
        id: UUID(), runID: "a", attempt: "1", conversation: c.id, providerRequestID: "p",
        tool: "shell", detail: "ls", agent: .codex, deadline: .infinity)
      let listed = try db.statuses(pending: [request]).first { $0.id == c.id }
      XCTAssertEqual(listed?.attention, .approval)
      XCTAssertEqual(listed?.approvals, 1)
      try db.rows("UPDATE turns SET status='completed' WHERE id='a'")
    }
    XCTAssertEqual(try status(c), .unread)
    try db.markRead(c.id, turn: "a")
    XCTAssertEqual(try status(c), .idle)

    try turn("b", in: c, status: "failed")
    XCTAssertEqual(try status(c), .failed)
    XCTAssertEqual(try db.statuses().first { $0.id == c.id }?.lastTurn, "b")
    try db.markRead(c.id, turn: "b")
    // The marker only moves forward.
    try db.markRead(c.id, turn: "a")
    XCTAssertEqual(try status(c), .idle)
    XCTAssertThrowsError(try db.markRead(research.id, turn: "b"))
  }

  func testAbandonedRunIsRecoveredOnRead() throws {
    let c = try db.create(.research, project: nil, agent: .codex)
    try turn("a", in: c, status: "running")
    XCTAssertEqual(try status(c), .failed)
    XCTAssertEqual(try db.statuses().first?.lastStatus, "interrupted")
  }

  func testUpgradeMarksExistingHistoryRead() throws {
    let done = try db.create(.research, project: nil, agent: .codex)
    let live = try db.create(.research, project: nil, agent: .codex)
    try turn("a", in: done, status: "completed")
    try turn("b", in: live, status: "running")
    try db.rows("DROP TABLE reads")
    let upgraded = try Store(root: db.root)
    try withExtendedLifetime(try upgraded.lease(live)) {
      let found = Dictionary(
        uniqueKeysWithValues: try upgraded.statuses().map { ($0.id, $0.attention) })
      XCTAssertEqual(found[done.id], .idle)
      XCTAssertEqual(found[live.id], .running)
      try upgraded.rows("UPDATE turns SET status='completed' WHERE id='b'")
    }
    XCTAssertEqual(try upgraded.statuses().first { $0.id == live.id }?.attention, .unread)
  }
}

final class AttentionAlertTests: XCTestCase {
  private func s(
    _ id: String, _ attention: Attention, turn: String? = "t", approvals: Int = 0
  ) -> ConversationStatus {
    ConversationStatus(
      id: id, kind: .chat, title: id, attention: attention, approvals: approvals, lastTurn: turn,
      lastStatus: nil, detail: "", activity: 0)
  }
  private func alerts(
    _ before: [ConversationStatus], _ after: [ConversationStatus], visible: String? = nil
  ) -> [AttentionAlert] {
    AttentionAlert.changes(
      from: Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) }), to: after,
      visible: visible)
  }

  func testTransitionsThatAlert() {
    XCTAssertEqual(alerts([s("a", .running)], [s("a", .unread)]), [.finished(s("a", .unread))])
    XCTAssertEqual(alerts([s("a", .running)], [s("a", .failed)]), [.failed(s("a", .failed))])
    let asking = s("a", .approval, approvals: 1)
    XCTAssertEqual(alerts([s("a", .running)], [asking]), [.approval(asking)])
    // A second request in the same conversation alerts again.
    let more = s("a", .approval, approvals: 2)
    XCTAssertEqual(alerts([asking], [more]), [.approval(more)])
    // A run started by another client that already ended still alerts.
    XCTAssertEqual(alerts([], [s("b", .unread)]), [.finished(s("b", .unread))])
    // A newer turn that also ended unread alerts again.
    XCTAssertEqual(
      alerts([s("a", .unread, turn: "1")], [s("a", .unread, turn: "2")]),
      [.finished(s("a", .unread, turn: "2"))])
  }

  func testQuietTransitions() {
    XCTAssertEqual(alerts([s("a", .unread)], [s("a", .unread)]), [])
    XCTAssertEqual(alerts([s("a", .approval, approvals: 2)], [s("a", .approval, approvals: 1)]), [])
    XCTAssertEqual(alerts([s("a", .idle)], [s("a", .running)]), [])
    XCTAssertEqual(alerts([s("a", .unread)], [s("a", .idle)]), [])
    XCTAssertEqual(alerts([s("a", .running)], [s("a", .unread)], visible: "a"), [])
  }
}
