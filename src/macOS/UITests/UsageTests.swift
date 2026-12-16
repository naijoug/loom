import LoomCore
import XCTest

/// Per-turn usage, conversation totals and the failure card's fix buttons, with the
/// Claude fixture.
final class UsageTests: XCTestCase {
  func testOrderedToolCardsAndHistoryReload() throws {
    continueAfterFailure = false
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let store = try Store(root: tmp.appendingPathComponent("data"))
    let project = try store.register(tmp.path)
    let chat = try store.create(.chat, project: project.id, agent: .claude, title: "工具顺序")
    let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": store.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    app.launch()
    defer { app.terminate() }
    let row = app.buttons["conversation-" + chat.id]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("TIMELINE")
    app.buttons["send"].click()
    func verify() {
      XCTAssertTrue(app.staticTexts["检查结束。"].waitForExistence(timeout: 15))
      // Rich timeline: each tool is a row (tool-card-N) next to the text it follows.
      let first = app.buttons["tool-card-1"]
      let second = app.buttons["tool-card-2"]
      XCTAssertTrue(first.exists && second.exists)
      XCTAssertLessThan(first.frame.minY, second.frame.minY)
      XCTAssertFalse(app.buttons["tool-card-3"].exists)
      first.click()
      XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:
        "label CONTAINS %@ OR value CONTAINS %@", "Tests passed", "Tests passed")).firstMatch
        .waitForExistence(timeout: 4))
    }
    verify()
    app.terminate()
    app.launch()
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    verify()
  }

  func testSwitchModelOnRetryKeepsDraftAndOtherChat() throws {
    continueAfterFailure = false
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let store = try Store(root: tmp.appendingPathComponent("data"))
    let project = try store.register(tmp.path)
    let a = try store.create(.chat, project: project.id, agent: .claude, model: "unavailable", title: "Alpha")
    let b = try store.create(.chat, project: project.id, agent: .claude, model: "haiku", title: "Beta")
    let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": store.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    app.launch()
    defer { app.terminate() }
    func press(_ id: String) {
      let button = app.buttons[id]
      XCTAssertTrue(button.waitForExistence(timeout: 12), id)
      button.click()
    }
    let editor = app.textViews.firstMatch
    let undo = app.buttons["cancel-model-change"]
    press("conversation-" + a.id)
    editor.click()
    editor.typeText("MODEL_UNAVAILABLE")
    press("send")
    press("failure-model")
    press("model-option-opus")
    XCTAssertTrue(undo.waitForExistence(timeout: 4))
    press("conversation-" + b.id)
    XCTAssertFalse(undo.exists)
    press("conversation-" + a.id)
    press("cancel-model-change")
    XCTAssertFalse(undo.exists)
    press("composer-model")
    press("model-option-sonnet")
    XCTAssertTrue(undo.waitForExistence(timeout: 4))
    XCTAssertEqual(try WorkspaceTests.values(store.root,
      "SELECT model FROM conversations ORDER BY title"), ["unavailable", "haiku"])
    editor.click()
    editor.typeText("draft")
    press("turn-retry")
    XCTAssertTrue(app.staticTexts["First answer."].waitForExistence(timeout: 12))
    XCTAssertTrue(app.staticTexts["model-rebuilt"].waitForExistence(timeout: 5))
    XCTAssertEqual(editor.value as? String, "draft")
    XCTAssertFalse(undo.exists)
    XCTAssertEqual(try WorkspaceTests.values(store.root,
      "SELECT model FROM conversations ORDER BY title"), ["sonnet", "haiku"])
    XCTAssertEqual(try WorkspaceTests.values(store.root,
      "SELECT requestedModel FROM turn_attempts ORDER BY rowid"), ["unavailable", "sonnet"])
  }

  func testChatRetryAndEditProtectDraft() throws {
    continueAfterFailure = false
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let store = try Store(root: tmp.appendingPathComponent("data"))
    let project = try store.register(tmp.path)
    let c = try store.create(.chat, project: project.id, agent: .claude, title: "重试测试")
    let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": store.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_TEST_CHILD": tmp.appendingPathComponent("child").path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    app.launch()
    defer { app.terminate() }
    let row = app.buttons["conversation-" + c.id]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    let editor = app.textViews.firstMatch
    editor.click()
    editor.typeText("RETRY")
    app.buttons["send"].click()
    let retry = app.buttons["turn-retry"]
    XCTAssertTrue(retry.waitForExistence(timeout: 12))
    editor.click()
    editor.typeText("next")
    app.buttons["turn-edit"].click()
    app.buttons["追加"].click()
    XCTAssertEqual(editor.value as? String, "next\n\nRETRY")
    retry.click()
    XCTAssertTrue(app.staticTexts["First answer."].waitForExistence(timeout: 12))
    XCTAssertTrue(app.buttons["tool-card-1"].waitForExistence(timeout: 5))
    XCTAssertEqual(editor.value as? String, "next\n\nRETRY")
    XCTAssertFalse(retry.exists)
    XCTAssertEqual(
      try WorkspaceTests.values(store.root, "SELECT status||':'||question FROM turns ORDER BY rowid"),
      ["failed:RETRY", "completed:RETRY"])
  }

  func testUsageLineAndFailureFixes() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "claude", withExtension: nil))
    let store = try Store(root: tmp.appendingPathComponent("data"))
    let project = try store.register(tmp.path)
    let c = try store.create(.chat, project: project.id, agent: .claude, title: "用量与错误")
    let app = XCUIApplication()
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launchEnvironment = [
      "LOOM_DATA_DIR": store.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    app.launch()
    defer { app.terminate() }
    func send(_ text: String) {
      let editor = app.textViews.firstMatch
      editor.click()
      editor.typeText(text)
      app.buttons["send"].click()
    }

    let row = app.buttons["conversation-" + c.id]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.click()
    send("解释一下项目结构")
    let usage = app.staticTexts.matching(identifier: "turn-usage")
    XCTAssertTrue(usage.firstMatch.waitForExistence(timeout: 12))
    send("再看看 README")
    let deadline = Date().addingTimeInterval(12)
    while usage.count < 2 && Date() < deadline { usleep(200_000) }
    XCTAssertEqual(usage.count, 2)
    let line = usage.element(boundBy: 1)
    XCTAssertTrue(((line.value as? String) ?? line.label).contains("输入 1.0k（缓存 900）"))
    XCTAssertTrue(app.descendants(matching: .any)["usage-summary"].exists)

    send("UNAUTHORIZED")
    let check = app.buttons["检查设置"]
    XCTAssertTrue(check.waitForExistence(timeout: 12))
    XCTAssertTrue(app.staticTexts["认证或访问失败"].exists)
    check.click()
    XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))

    // Settings replaces the sidebar list; go back to reach the conversation.
    app.buttons["settings-back"].click()
    app.buttons["conversation-" + c.id].click()
    send("LOGIN")
    let login = app.buttons["去登录"]
    XCTAssertTrue(login.waitForExistence(timeout: 12))
    // The card must be scrolled into view, not left under the composer.
    let visible = Date().addingTimeInterval(3)
    while !login.isHittable && Date() < visible { usleep(100_000) }
    XCTAssertTrue(login.isHittable)
    XCTAssertTrue(app.staticTexts["Agent 未登录"].exists)
    login.click()
    // The login terminal starts at once, so its tab shows instead of the launcher.
    let tab = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "· 登录", "· 登录")
    ).firstMatch
    if !tab.waitForExistence(timeout: 8) {
      let tree = XCTAttachment(string: app.windows.firstMatch.debugDescription)
      tree.name = "terminal-page-tree"
      tree.lifetime = .keepAlways
      add(tree)
      XCTFail("Login terminal tab did not appear")
    }
  }
}
