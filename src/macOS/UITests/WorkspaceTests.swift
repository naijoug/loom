import Darwin
import LoomCore
import SQLite3
import XCTest

final class WorkspaceTests: XCTestCase {
  // The sandboxed XCTest runner can inspect its own temporary profile. Actual
  // cross-client socket assertions are driven by the standalone CLI process.
  static func values(_ root: URL, _ query: String) throws -> [String] {
    var db: OpaquePointer?
    var statement: OpaquePointer?
    defer {
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }
    let path = root.appendingPathComponent("runtime-v2/runtime.sqlite").path
    guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
      sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK
    else { throw LoomError("Cannot inspect test database") }
    var result = [String]()
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_ROW:
        result.append(sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? "")
      case SQLITE_DONE: return result
      default: throw LoomError("Could not read test projection")
      }
    }
  }
  private func values(_ root: URL, _ query: String) throws -> [String] {
    try Self.values(root, query)
  }

  func testProjectDraftsAccessAndConcurrentApprovals() throws {
    continueAfterFailure = false
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let store = try Store(root: tmp.appendingPathComponent("data"))
    // Only Claude: with Loom Agent as the default, opening a Claude chat would re-skin the page
    // and animate the composer while the test clicks its chips.
    try store.saveAgent(.loom, enabled: false, path: nil, model: nil)
    func chat(_ name: String) throws -> Conversation {
      let folder = tmp.appendingPathComponent(name)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      return try store.create(.chat, project: store.register(folder.path).id, agent: .claude, title: name)
    }
    let a = try chat("Alpha")
    let b = try chat("Beta")
    let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": store.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    func select(_ c: Conversation) {
      let row = app.buttons["conversation-" + c.id]
      XCTAssertTrue(row.waitForExistence(timeout: 10))
      row.click()
    }
    func mode(_ value: String, verify: Bool = false) {
      app.buttons["turn-access"].click()
      let button = app.buttons["access-mode-" + value]
      XCTAssertTrue(button.waitForExistence(timeout: 3))
      if verify { XCTAssertTrue(button.isSelected) }
      button.click()
    }
    let editor = app.textViews.firstMatch
    app.launch()
    defer { app.terminate() }
    select(a)
    mode("auto")
    mode("full")
    app.typeKey("n", modifierFlags: .command)
    mode("ask", verify: true)
    editor.click()
    editor.typeText("draft A")
    select(b)
    mode("ask", verify: true)
    app.typeKey("n", modifierFlags: .command)
    XCTAssertEqual(editor.value as? String, "")
    editor.click()
    editor.typeText("draft B")
    select(a)
    mode("full", verify: true)
    app.typeKey("n", modifierFlags: .command)
    XCTAssertEqual(editor.value as? String, "draft A")
    app.terminate()
    app.launch()
    select(a)
    mode("ask", verify: true)
    for c in [a, b] {
      select(c)
      XCTAssertFalse(app.buttons["approval-allow"].exists)
      editor.click()
      editor.typeText("APPROVAL")
      app.buttons["send"].click()
      XCTAssertTrue(app.buttons["approval-allow"].waitForExistence(timeout: 10))
    }
    app.buttons["approval-deny"].click()
    XCTAssertTrue(app.staticTexts["denied"].waitForExistence(timeout: 8))
    select(a)
    app.buttons["approval-allow"].click()
    XCTAssertTrue(app.staticTexts["approved"].waitForExistence(timeout: 8))
  }

  func testNativeWindowAndResearchComposer() throws {
    let data = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: data) }
    // Loom Agent is the default but has no provider here; the composer should use an installed agent.
    try Store(root: data).saveAgent(.loom, enabled: false, path: nil, model: nil)
    let app = XCUIApplication()
    app.launchEnvironment["LOOM_CLAUDE_PATH"] = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil)
    ).path
    app.launchEnvironment["LOOM_DATA_DIR"] = data.path
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launch()
    XCTAssertTrue(app.buttons["section-chat"].waitForExistence(timeout: 10))
    app.buttons["section-research"].click()
    XCTAssertTrue(app.staticTexts["新研究"].waitForExistence(timeout: 4))
    app.textViews.firstMatch.click()
    app.textViews.firstMatch.typeText("Investigate configuration")
    XCTAssertTrue(app.buttons["send"].isEnabled)
    app.buttons["section-chat"].click()
    app.buttons["section-research"].click()
    XCTAssertTrue(app.buttons["send"].isEnabled)
    app.terminate()
  }

  func testDesktopChatAndResearchSource() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let legacy = try Store(root: tmp.appendingPathComponent("data"))
    let project = try legacy.register(tmp.path)
    let c = try legacy.create(
      .chat, project: project.id, agent: .claude, title: "Test conversation")
    let r = try legacy.create(
      .research, project: project.id, agent: .claude, title: "Test research")
    try "enum Config {\n    static let limit = 37\n}".write(
      to: tmp.appendingPathComponent("Config.swift"), atomically: true, encoding: .utf8)
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": legacy.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    app.launch()
    let row = app.buttons["conversation-" + c.id]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("Desktop question")
    app.buttons["send"].click()
    XCTAssertTrue(app.staticTexts["First answer."].waitForExistence(timeout: 12))
    XCTAssertEqual(try values(legacy.root, "SELECT status FROM turns").last, "completed")
    app.buttons["section-research"].click()
    let researchRow = app.buttons["conversation-" + r.id]
    XCTAssertTrue(researchRow.waitForExistence(timeout: 6))
    researchRow.click()
    let heading = app.staticTexts["Test research"]
    if !heading.waitForExistence(timeout: 2) { researchRow.click() }
    XCTAssertTrue(heading.waitForExistence(timeout: 4))
    editor.click()
    editor.typeText("Find the limit")
    app.buttons["send"].click()
    let ref = app.buttons["Config.swift#L2-L2"]
    XCTAssertTrue(ref.waitForExistence(timeout: 12))
    ref.click()
    XCTAssertTrue(app.buttons["source-done"].waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "limit = 37", "limit = 37")
      ).firstMatch.exists)
    app.terminate()
  }

  func testDetachedApprovalSurvivesAppExitAndReopen() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let legacy = try Store(root: temp)
    let project = try legacy.register(temp.path)
    let c = try legacy.create(.chat, project: project.id, agent: .claude, title: "Background chat")
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let external = ProcessInfo.processInfo.environment["LOOM_P2_UI_PROFILE"]
    let chat = ProcessInfo.processInfo.environment["LOOM_P2_UI_CHAT"] ?? c.id
    let app = XCUIApplication()
    app.launchArguments = ["--loom-p2-ui=" + chat]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": external ?? temp.path, "LOOM_CLAUDE_PATH": fixture.path,
    ]
    app.launch()
    let row = app.buttons["conversation-" + chat]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("APPROVAL")
    app.buttons["turn-access"].click()
    app.buttons["access-mode-ask"].click()
    app.buttons["send"].click()
    XCTAssertTrue(app.buttons["approval-allow"].waitForExistence(timeout: 8))
    app.terminate()
    if let external {
      // The independent CLI waits for this GUI PID to exit, approves and
      // consumes the remaining events before the window reattaches.
      let finished = NSPredicate { _, _ in
        (try? self.values(URL(fileURLWithPath: external), "SELECT status FROM turns").last)
          == "completed"
      }
      XCTAssertEqual(
        XCTWaiter.wait(
          for: [XCTNSPredicateExpectation(predicate: finished, object: nil)], timeout: 20),
        .completed)
    } else {
      XCTAssertEqual(try values(temp, "SELECT status FROM turns"), ["running"])
    }
    app.launch()
    defer { app.terminate() }
    if external == nil {
      // Reopening on the new-chat page offers navigation, never a cross-chat allow button.
      let open = app.buttons["approval-open"]
      XCTAssertTrue(open.waitForExistence(timeout: 8))
      XCTAssertFalse(app.buttons["approval-allow"].exists)
      open.click()
      let allow = app.buttons["approval-allow"]
      XCTAssertTrue(allow.waitForExistence(timeout: 8))
      allow.click()
    }
    app.buttons["conversation-" + chat].click()
    XCTAssertTrue(app.staticTexts["approved"].waitForExistence(timeout: 6))
    XCTAssertTrue(try legacy.history(c.id).isEmpty)
  }

  func testEnableLocalAgentInSettingsAndRunResearch() throws {
    continueAfterFailure = false
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let legacy = try Store(root: temp)
    // Loom Agent is the default agent; turn it off too so only the agent under test remains.
    for agent in Agent.builtIns + [.loom] {
      try legacy.saveAgent(agent, enabled: false, path: nil, model: nil)
    }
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
    XCTAssertEqual(try values(temp, "SELECT enabled FROM local_agents WHERE agent='claude'"), ["1"])
    XCTAssertEqual(
      try values(temp, "SELECT path IS NULL FROM local_agents WHERE agent='claude'"), ["1"])
    let options = app.descendants(matching: .any).matching(identifier: "options-claude").firstMatch
    XCTAssertTrue(options.waitForExistence(timeout: 8), app.debugDescription)
    options.click()
    app.menuItems["测试模型…"].click()
    let confirm = app.windows.buttons["测试模型"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 4))
    confirm.click()
    let verified = app.staticTexts.containing(
      NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", "模型已响应", "模型已响应")
    ).firstMatch
    XCTAssertTrue(verified.waitForExistence(timeout: 10))
    XCTAssertEqual(try values(temp, "SELECT count(*) FROM conversations WHERE kind='chat'"), ["0"])
    // Settings takes over the sidebar; leave it first.
    app.buttons["settings-back"].click()
    app.buttons["section-chat"].click()
    app.terminate()
    app.launch()
    app.buttons["section-research"].click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("Find the limit")
    app.buttons["send"].click()
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(
          format: "label CONTAINS %@ OR value CONTAINS %@", "The limit is 37", "The limit is 37")
      ).firstMatch.waitForExistence(timeout: 12))
    XCTAssertEqual(
      try values(temp, "SELECT agent FROM conversations WHERE kind='research' AND model IS NULL"),
      ["claude"])
    XCTAssertEqual(
      try values(temp, "SELECT path IS NULL FROM local_agents WHERE agent='claude'"), ["1"])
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
        app.buttons["send"].click()
      }
      for item in cases {
        try XCTContext.runActivity(named: (try XCTUnwrap(item["agent"])) + " " + kind) { _ in
          try select(item, kind)
          let idle = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.buttons["stop"])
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
    let legacy = try Store(root: temp)
    let project = try legacy.register(temp.path)
    let c = try legacy.create(.chat, project: project.id, agent: .claude, title: "Approval test")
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
      app.buttons["turn-access"].click()
      app.buttons["access-mode-ask"].click()
      app.buttons["send"].click()
      let decision = app.buttons[allow ? "approval-allow" : "approval-deny"]
      XCTAssertTrue(decision.waitForExistence(timeout: 8), app.debugDescription)
      decision.click()
      XCTAssertTrue(app.staticTexts[allow ? "approved" : "denied"].waitForExistence(timeout: 8))
      XCTAssertTrue(app.staticTexts[allow ? "已允许" : "已拒绝"].waitForExistence(timeout: 8))
      XCTAssertEqual(try values(temp, "SELECT status FROM turns ORDER BY rowid").last, "completed")
      let events = try values(temp, "SELECT value FROM events WHERE type='approval' ORDER BY rowid")
      XCTAssertTrue(
        events.last?.hasSuffix(allow ? "delivered · allow" : "delivered · deny") == true)
    }
    let runtime = try values(temp, "SELECT value FROM events WHERE type='runtime' ORDER BY rowid")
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
    app.buttons["send"].click()
    let response = app.staticTexts.containing(
      NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", label + "=42", label + "=42")
    ).firstMatch
    XCTAssertTrue(response.waitForExistence(timeout: 180))
    let stop = app.buttons["stop"]
    let finished = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"), object: stop)
    XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 30), .completed)
    app.buttons["section-research"].click()
    app.buttons["conversation-" + research].click()
    let ref = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Config.swift#"))
      .firstMatch
    XCTAssertTrue(ref.waitForExistence(timeout: 8))
    ref.click()
    XCTAssertTrue(app.buttons["source-done"].waitForExistence(timeout: 8))
    app.terminate()
  }
}
