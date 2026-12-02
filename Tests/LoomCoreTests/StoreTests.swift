import XCTest

@testable import LoomCore

final class StoreTests: XCTestCase {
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
  func testProjectScopeAndIndependentReaders() throws {
    let p = try db.register(root.path)
    XCTAssertEqual(try db.register(root.path).id, p.id)
    XCTAssertThrowsError(try db.create(.chat, project: nil, agent: .codex))
    let c = try db.create(.chat, project: p.id, agent: .codex)
    let other = try Store(root: db.root)
    XCTAssertEqual(try other.conversations(.chat).first?.id, c.id)
    XCTAssertTrue(try other.conversations(.research).isEmpty)
    try withExtendedLifetime(db.lease(c)) { XCTAssertThrowsError(try other.lease(c)) }
    XCTAssertNoThrow(try other.lease(c))
  }
  func testReadOnlyAndInterruptedRecovery() throws {
    let c = try db.create(.research, project: nil, agent: .codex)
    XCTAssertThrowsError(try db.send(c.id, question: "Q", allowWrite: true))
    let live = try db.lease(c)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t',?,'r','Q','running')",
      [c.id])
    try withExtendedLifetime(live) { XCTAssertEqual(try db.history(c.id).first?.status, "running") }
  }
  func testRestartAndIdempotency() throws {
    let c = try db.create(.research, project: nil, agent: .claude)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t',?,'request','Q','running')",
      [c.id])
    XCTAssertEqual(try db.history(c.id).first?.status, "interrupted")
    XCTAssertEqual(try db.send(c.id, question: "Q", request: "request").id, "t")
    XCTAssertThrowsError(try db.send(c.id, question: "Different", request: "request"))
  }
  func testReferencesRecheckScopeAndContents() throws {
    let project = root.appendingPathComponent("project")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    let p = try db.register(project.path)
    let c = try db.create(.research, project: p.id, agent: .codex)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t',?,'r','Q','completed')",
      [c.id])
    let source = project.appendingPathComponent("Source.swift")
    try Data("first\nsecond\n".utf8).write(to: source)
    try FileManager.default.createSymbolicLink(
      at: project.appendingPathComponent("alias"), withDestinationURL: source)
    try db.captureReferences(
      "t",
      answer:
        "(loom-src:Source.swift#L2-L2) (loom-src:../secret#L1) (loom-src:alias#L1) (loom-src:Source.swift#L92)",
      conversation: c)
    let refs = try db.citations("t")
    XCTAssertEqual(refs.count, 4)
    let valid = try XCTUnwrap(refs.first(where: \.verified))
    XCTAssertEqual(refs.filter(\.verified).count, 1)
    XCTAssertEqual(try db.source("t", citation: valid).text, "second")
    try Data("first\nchanged\n".utf8).write(to: source)
    XCTAssertTrue(try db.source("t", citation: valid).changed)
    try FileManager.default.removeItem(at: source)
    XCTAssertThrowsError(try db.source("t", citation: valid))
  }
}
