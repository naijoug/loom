import LoomCore
import XCTest

final class ACPTests: XCTestCase {
  func testRegisterDetectedAgentAndSendAuthorizedChat() throws {
    continueAfterFailure = false
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try Store(root: root.appendingPathComponent("data"))
    _ = try store.register(root.path)
    // Loom Agent is the default agent; turn it off too so only the agent under test remains.
    for agent in Agent.builtIns + [.loom] {
      try store.saveAgent(agent, enabled: false, path: nil, model: nil)
    }
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "acp-peer", withExtension: nil))
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": store.root.path, "LOOM_ACP.COPILOT_PATH": fixture.path,
    ]
    app.launch()
    defer { app.terminate() }
    app.buttons["agent-settings"].click()
    app.buttons["add-acp"].click()
    let add = app.buttons["acp-register"]
    let ready = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "enabled == true"), object: add)
    XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    add.click()
    XCTAssertTrue(
      app.descendants(matching: .any).matching(identifier: "enable-acp.copilot").firstMatch
        .waitForExistence(timeout: 10))
    // Settings takes over the sidebar; leave it first.
    app.buttons["settings-back"].click()
    app.buttons["section-chat"].click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("Hello ACP")
    app.buttons["turn-access"].click()
    app.buttons["access-mode-ask"].click()
    app.buttons["send"].click()
    XCTAssertTrue(app.staticTexts["ACP OK"].waitForExistence(timeout: 12))
  }
}
