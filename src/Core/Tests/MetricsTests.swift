import Foundation
import XCTest

@testable import LoomCore

final class MetricsTests: XCTestCase {
  func testCodexRecordingGivesPerTurnUsageFromRunningTotals() throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../TestSupport/Fixtures/recordings/codex-0.175.0-usage.json")
    let doc = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    let turns = try XCTUnwrap(doc["turns"] as? [[String: Any]])
    let totals = turns.compactMap { TurnUsage.codex($0["total"] as? [String: Any]) }
    let lasts = turns.compactMap { TurnUsage.codex($0["last"] as? [String: Any]) }
    XCTAssertEqual(totals.count, 2)
    // The second turn's share of the thread total equals its only request.
    let second = totals[1].since(totals[0])
    XCTAssertEqual(second.input, lasts[1].input)
    XCTAssertEqual(second.cached, lasts[1].cached)
    XCTAssertEqual(second.output, lasts[1].output)
    XCTAssertEqual(totals[0].since(TurnUsage()), totals[0])
  }

  func testClaudeUsageAddsCacheToInput() {
    let usage = TurnUsage.claude([
      "input_tokens": 12, "cache_read_input_tokens": 900, "cache_creation_input_tokens": 100,
      "output_tokens": 40, "output_tokens_details": ["thinking_tokens": 7],
    ])
    XCTAssertEqual(
      usage,
      TurnUsage(input: 1012, cached: 900, cacheWrite: 100, output: 40, reasoning: 7))
    XCTAssertEqual(TurnUsage.claude(["service_tier": "standard"]), TurnUsage())
  }

  func testUsageSumKeepsMissingFieldsEmpty() {
    let sum = TurnUsage(input: 10, context: 5) + TurnUsage(input: 3, output: 2, context: 9)
    XCTAssertEqual(sum, TurnUsage(input: 13, output: 2, context: 9))
  }

  func testDiagnosticsAndKinds() {
    let samples: [(String, ErrorKind)] = [
      ("Not logged in · Please run /login", .notLoggedIn),
      ("Error: not logged in to Codex", .notLoggedIn),
      ("zsh: command not found: node", .missingCLI),
      ("Error: spawn codex ENOENT", .missingCLI),
      ("error: unexpected argument '--listen' found", .outdatedCLI),
      ("Unknown option: --input-format", .outdatedCLI),
      ("API Error: 401 Invalid bearer token", .auth),
      ("Invalid API key · Fix external API key", .auth),
      ("429 Too Many Requests", .quota),
      ("Credit balance is too low", .quota),
      ("model not found: gpt-x", .model),
      ("The model is not supported for this account: invalid model", .model),
      ("stream disconnected: connection reset", .network),
      ("upstream returned 503", .network),
      ("panic in tool runner", .agent),
      ("something odd happened", .agent),
    ]
    for (raw, kind) in samples {
      XCTAssertEqual(ErrorKind.of(safeDiagnostic(raw)), kind, raw)
    }
    XCTAssertEqual(ErrorKind.of("thread/start: " + Diagnostic.auth), .auth)
    XCTAssertEqual(ErrorKind.of("Agent returned an empty answer"), .emptyAnswer)
    XCTAssertEqual(
      ErrorKind.of("Cannot find Codex. Choose its executable in Agent Settings."), .missingCLI)
  }

  func testStderrKeepsThePreciseCause() throws {
    let output = Pipe()
    let errors = Pipe()
    let inbox = PipeInbox(
      output: output.fileHandleForReading.fileDescriptor,
      errors: errors.fileHandleForReading.fileDescriptor)
    defer { inbox.close() }
    func write(_ text: String) { errors.fileHandleForWriting.write(Data(text.utf8)) }
    /// Waits for the reader thread, which can be late on a busy machine.
    func expect(_ diagnostic: String, line: UInt = #line) {
      let end = Date().addingTimeInterval(5)
      while inbox.lastDiagnostic != diagnostic && Date() < end { usleep(10_000) }
      XCTAssertEqual(inbox.lastDiagnostic, diagnostic, line: line)
    }
    write("Not logged in · Please run /login")
    expect(Diagnostic.notLoggedIn)
    write("Error: process exited")
    usleep(200_000)
    expect(Diagnostic.notLoggedIn)
    write("upstream returned 503")
    expect(Diagnostic.network)
  }
}

final class TurnMetricsStoreTests: XCTestCase {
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

  func testMetricsRoundTripAndOldTurns() throws {
    let c = try db.create(.research, project: nil, agent: .codex)
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('old',?,'r0','Q','completed')",
      [c.id])
    try db.transaction {
      try db.rows(
        "INSERT INTO turns(id,conversation,request,question,status) VALUES('new',?,'r1','Q','running')",
        [c.id])
      try db.startMetrics("new", at: 100)
    }
    try db.recordUsage("new", TurnUsage(input: 50, output: 5, contextWindow: 1000))
    // A later report replaces what it carries and keeps the rest.
    try db.recordUsage("new", TurnUsage(input: 80, costMicros: 1500))
    try db.transaction {
      try db.rows("UPDATE turns SET status='failed' WHERE id='new'")
      try db.finishMetrics("new", errorKind: .quota, at: 112.5)
    }
    let history = try db.history(c.id)
    XCTAssertNil(history[0].metrics)
    XCTAssertNil(history[0].errorKind)
    let metrics = try XCTUnwrap(history[1].metrics)
    XCTAssertEqual(metrics.duration, 12.5)
    XCTAssertEqual(
      metrics.usage, TurnUsage(input: 80, output: 5, contextWindow: 1000, costMicros: 1500))
    XCTAssertEqual(history[1].errorKind, .quota)

    // Older clients decode the wire format without the new keys, and new ones decode old data.
    let decoded = try JSONDecoder().decode(
      Turn.self,
      from: Data(
        #"{"id":"t","request":"r","question":"q","answer":"a","status":"completed","detail":"","tools":[]}"#
          .utf8))
    XCTAssertNil(decoded.metrics)
  }

  func testUpgradeAddsTheTable() throws {
    try db.rows("DROP TABLE turn_metrics")
    let upgraded = try Store(root: db.root)
    XCTAssertFalse(
      try upgraded.rows("SELECT 1 FROM sqlite_master WHERE name='turn_metrics'").isEmpty)
  }
}
