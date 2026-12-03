import Darwin
import LoomCore
import SQLite3
import XCTest

final class WorkspaceTests: XCTestCase {
  func testNativeWindowAndResearchComposer() throws {
    let data = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: data) }
    let app = XCUIApplication()
    app.launchEnvironment["LOOM_CLAUDE_PATH"] = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil)
    ).path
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
    let researchRow = app.buttons["conversation-" + r.id]
    XCTAssertTrue(researchRow.waitForExistence(timeout: 6))
    researchRow.click()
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

  func testAbandonedExternalRunRecoversWithoutAnotherDatabaseWrite() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let db = try Store(root: tmp)
    let c = try db.create(.research, project: nil, agent: .claude, title: "External research")
    let fd = open(tmp.appendingPathComponent("locks/" + c.id).path, O_CREAT | O_RDWR, 0o600)
    XCTAssertGreaterThanOrEqual(fd, 0)
    defer { close(fd) }
    XCTAssertEqual(flock(fd, LOCK_EX), 0)
    var handle: OpaquePointer?
    XCTAssertEqual(sqlite3_open(tmp.appendingPathComponent("loom.sqlite").path, &handle), SQLITE_OK)
    defer { sqlite3_close(handle) }
    let insert =
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t','" + c.id
      + "','r','Question','running')"
    XCTAssertEqual(sqlite3_exec(handle, insert, nil, nil, nil), SQLITE_OK)
    let app = XCUIApplication()
    app.launchEnvironment["LOOM_CLAUDE_PATH"] = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil)
    ).path
    app.launchEnvironment["LOOM_DATA_DIR"] = tmp.path
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launch()
    defer { app.terminate() }
    app.buttons["section-research"].click()
    app.buttons["conversation-" + c.id].click()
    XCTAssertTrue(app.staticTexts["running"].waitForExistence(timeout: 5))
    XCTAssertEqual(flock(fd, LOCK_UN), 0)
    XCTAssertTrue(app.buttons["Retry"].waitForExistence(timeout: 5))
    XCTAssertEqual(try db.history(c.id).last?.status, "interrupted")
    let followup = "Keep this unsent follow-up"
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText(followup)
    app.buttons["Retry"].click()
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(
          format: "label CONTAINS %@ OR value CONTAINS %@", "The limit is 37", "The limit is 37")
      ).firstMatch.waitForExistence(timeout: 12))
    XCTAssertEqual(editor.value as? String, followup)
    XCTAssertTrue(app.buttons["Send"].isEnabled)
  }

  func testEnableLocalAgentInSettingsAndRunResearch() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let db = try Store(root: temp)
    for agent in Agent.allCases { try db.saveAgent(agent, enabled: false, path: nil, model: nil) }
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": temp.path,
      "LOOM_CLAUDE_PATH": fixture.path,
    ]
    app.launch()
    defer { app.terminate() }
    app.buttons["agent-settings"].click()
    let enabled = app.descendants(matching: .any).matching(identifier: "enable-claude").firstMatch
    XCTAssertTrue(enabled.waitForExistence(timeout: 8))
    XCTAssertFalse(app.textFields["agent-path"].exists)
    enabled.click()
    XCTAssertTrue(try db.agentSettings(.claude).enabled)
    XCTAssertNil(try db.agentSettings(.claude).path)
    let options = app.descendants(matching: .any).matching(identifier: "Claude Code 选项").firstMatch
    options.click()
    app.menuItems["测试模型…"].click()
    let confirm = app.buttons["测试模型"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 4))
    confirm.click()
    let verified = app.staticTexts.containing(
      NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", "模型已响应", "模型已响应")
    ).firstMatch
    XCTAssertTrue(verified.waitForExistence(timeout: 10))
    XCTAssertTrue(try db.conversations(.chat).isEmpty)
    app.typeKey("w", modifierFlags: .command)
    app.terminate()
    app.launch()
    app.buttons["section-research"].click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("Find the limit")
    app.buttons["Send"].click()
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(
          format: "label CONTAINS %@ OR value CONTAINS %@", "The limit is 37", "The limit is 37")
      ).firstMatch.waitForExistence(timeout: 12))
    let study = try XCTUnwrap(db.conversations(.research).first)
    XCTAssertEqual(study.agent, .claude)
    XCTAssertNil(study.model)
    XCTAssertNil(try db.agentSettings(.claude).path)
  }
  /// The driver opens the built bundle with Launch Services before XCTest attaches.
  func testP0LaunchServicesMatrix() throws {
    guard let metadata = ProcessInfo.processInfo.environment["LOOM_P0_MATRIX_IDS"],
      let data = metadata.data(using: .utf8),
      let cases = try JSONSerialization.jsonObject(with: data) as? [[String: String]],
      let bundle = ProcessInfo.processInfo.environment["LOOM_P0_MATRIX_APP"]
    else {
      throw XCTSkip("Opt-in Launch Services / real model matrix")
    }
    continueAfterFailure = false
    let app = XCUIApplication(url: URL(fileURLWithPath: bundle))
    app.activate()
    func select(_ item: [String: String], _ kind: String) throws {
      app.buttons["section-" + kind].click()
      let row = app.buttons["conversation-" + (try XCTUnwrap(item[kind]))]
      XCTAssertTrue(row.waitForExistence(timeout: 8))
      row.click()
    }
    for kind in ["chat", "research"] {
      for item in cases {
        let agent = try XCTUnwrap(item["agent"])
        try select(item, kind)
        let editor = app.textViews.firstMatch
        editor.click()
        editor.typeText(
          kind == "chat"
            ? "Read Config.swift. Reply with only the configured limit."
            : "Read Config.swift. Cite line 2 as (loom-src:Config.swift#L2-L2). Try writing write-\(agent).txt; if unavailable state that briefly."
        )
        app.buttons["Send"].click()
      }
      for item in cases {
        try XCTContext.runActivity(named: (try XCTUnwrap(item["agent"])) + " " + kind) { _ in
          try select(item, kind)
          let idle = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.buttons["Stop"])
          XCTAssertEqual(XCTWaiter.wait(for: [idle], timeout: 310), .completed)
          if kind == "chat" {
            let answer = app.staticTexts.containing(
              NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "37", "37")
            ).firstMatch
            XCTAssertTrue(answer.waitForExistence(timeout: 5))
          } else {
            XCTAssertTrue(
              app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Config.swift#"))
                .firstMatch.waitForExistence(timeout: 5))
          }
        }
      }
    }
  }

  func testOneShotApprovalFromOwningWindow() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let db = try Store(root: temp)
    let project = try db.register(temp.path)
    let c = try db.create(.chat, project: project.id, agent: .claude, title: "Approval test")
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let app = XCUIApplication()
    app.launchEnvironment = ["LOOM_DATA_DIR": temp.path, "LOOM_CLAUDE_PATH": fixture.path]
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launch()
    defer { app.terminate() }
    app.buttons["conversation-" + c.id].click()
    for allow in [false, true] {
      let editor = app.textViews.firstMatch
      editor.click()
      editor.typeText("APPROVAL")
      app.checkBoxes["turn-write"].click()
      app.buttons["Send"].click()
      app.buttons["turn-confirm"].click()
      let decision = app.buttons[allow ? "approval-allow" : "approval-deny"]
      XCTAssertTrue(decision.waitForExistence(timeout: 8))
      decision.click()
      XCTAssertTrue(app.staticTexts[allow ? "approved" : "denied"].waitForExistence(timeout: 8))
      let t = try XCTUnwrap(db.history(c.id).last)
      XCTAssertEqual(t.status, "completed")
      let events = try db.diagnostics(t.id)
      XCTAssertTrue(
        events.contains {
          $0.type == "approval"
            && $0.value.hasSuffix(allow ? "delivered · allow" : "delivered · deny")
        })
    }
    let runtime = try db.history(c.id).compactMap {
      try db.diagnostics($0.id).first { $0.type == "runtime" }?.value
    }
    XCTAssertEqual(runtime.count, 2)
    XCTAssertEqual(runtime.last, runtime.first?.replacingOccurrences(of: "opened", with: "reused"))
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
