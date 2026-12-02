import LoomCore
import XCTest

final class WorkspaceTests: XCTestCase {
  func testNativeWindowAndResearchComposer() throws {
    let data = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: data) }
    let app = XCUIApplication()
    app.launchEnvironment["LOOM_DATA_DIR"] = data.path
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launch()
    XCTAssertTrue(app.buttons["section-chat"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Send"].isEnabled)
    app.buttons["section-research"].click()
    XCTAssertTrue(app.staticTexts["New research"].waitForExistence(timeout: 4))
    app.textViews.firstMatch.click()
    app.textViews.firstMatch.typeText("Investigate configuration")
    XCTAssertTrue(app.buttons["Send"].isEnabled)
    app.buttons["section-chat"].click()
    app.buttons["section-research"].click()
    XCTAssertTrue(app.buttons["Send"].isEnabled)
    app.terminate()
  }

  func testDesktopChatAndResearchSource() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let db = try Store(root: tmp.appendingPathComponent("data"))
    let project = try db.register(tmp.path)
    let c = try db.create(.chat, project: project.id, agent: .claude, title: "Test conversation")
    let r = try db.create(.research, project: project.id, agent: .claude, title: "Test research")
    try "enum Config {\n    static let limit = 37\n}".write(
      to: tmp.appendingPathComponent("Config.swift"), atomically: true, encoding: .utf8)
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = ["LOOM_DATA_DIR": db.root.path, "LOOM_CLAUDE_PATH": fixture.path]
    app.launch()
    let row = app.buttons["conversation-" + c.id]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("Desktop question")
    app.buttons["Send"].click()
    XCTAssertTrue(app.staticTexts["First answer."].waitForExistence(timeout: 12))
    XCTAssertEqual(try db.history(c.id).last?.status, "completed")
    app.buttons["section-research"].click()
    app.buttons["conversation-" + r.id].click()
    editor.click()
    editor.typeText("Find the limit")
    app.buttons["Send"].click()
    let ref = app.buttons["Config.swift#L2-L2"]
    XCTAssertTrue(ref.waitForExistence(timeout: 12))
    ref.click()
    XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
    let turn = try XCTUnwrap(db.history(r.id).last)
    let citation = try XCTUnwrap(db.citations(turn.id).first)
    XCTAssertTrue(try db.source(turn.id, citation: citation).text.contains("37"))
    app.terminate()
  }

  func testRealCodexContinuesCLIHistory() throws {
    let env = ProcessInfo.processInfo.environment
    guard let data = env["LOOM_UI_ACCEPTANCE_DATA"], let chat = env["LOOM_UI_ACCEPTANCE_CHAT"],
      let research = env["LOOM_UI_ACCEPTANCE_RESEARCH"]
    else { throw XCTSkip("Opt-in real model test; see README") }
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = ["LOOM_DATA_DIR": data]
    app.launch()
    let conversation = app.buttons["conversation-" + chat]
    XCTAssertTrue(conversation.waitForExistence(timeout: 10))
    conversation.click()
    let editor = app.textViews.firstMatch
    editor.click()
    let label = "Result" + UUID().uuidString.prefix(6)
    editor.typeText(
      "Read Config.swift. Return the configured limit plus five, in the form \(label)=NN.")
    app.buttons["Send"].click()
    let response = app.staticTexts.containing(
      NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", label + "=42", label + "=42")
    ).firstMatch
    XCTAssertTrue(response.waitForExistence(timeout: 180))
    let stop = app.buttons["Stop"]
    let finished = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"), object: stop)
    XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 30), .completed)
    app.buttons["section-research"].click()
    app.buttons["conversation-" + research].click()
    let ref = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Config.swift#"))
      .firstMatch
    XCTAssertTrue(ref.waitForExistence(timeout: 8))
    ref.click()
    XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 8))
    app.terminate()
  }
}
