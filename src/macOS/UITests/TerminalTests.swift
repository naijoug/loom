import AppKit
import LoomCore
import SwiftTerm
import XCTest

final class TerminalTests: XCTestCase {
  @MainActor func testMarkedCandidatesOnlySendCommittedChinese() {
    final class Sink: TerminalViewDelegate {
      var sent = Data()
      func send(source: TerminalView, data: ArraySlice<UInt8>) { sent.append(contentsOf: data) }
      func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
      func setTerminalTitle(source: TerminalView, title: String) {}
      func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
      func scrolled(source: TerminalView, position: Double) {}
      func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
      func clipboardCopy(source: TerminalView, content: Data) {}
    }
    let view = NativeTerminalView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
    let sink = Sink()
    view.terminalDelegate = sink
    let noRange = NSRange(location: NSNotFound, length: 0)
    view.setMarkedText(
      "zhong", selectedRange: NSRange(location: 5, length: 0), replacementRange: noRange)
    XCTAssertEqual(view.markedRange(), NSRange(location: 0, length: 5))
    view.setMarkedText(
      NSAttributedString(string: "中文"), selectedRange: NSRange(location: 2, length: 0),
      replacementRange: noRange)
    XCTAssertTrue(sink.sent.isEmpty)
    view.insertText(NSAttributedString(string: "中文"), replacementRange: noRange)
    XCTAssertEqual(String(decoding: sink.sent, as: UTF8.self), "中文")
    XCTAssertFalse(view.hasMarkedText())
  }

  @MainActor func testTerminalWindowReattachesToSameProcess() throws {
    continueAfterFailure = false
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let old = try Store(root: base.appendingPathComponent("data"))
    _ = try old.register(base.path)
    let fixture = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "terminal-agent", withExtension: nil))
    let app = XCUIApplication()
    app.launchEnvironment = [
      "LOOM_DATA_DIR": old.root.path, "LOOM_CLAUDE_PATH": fixture.path,
      "LOOM_CODEX_PATH": "/dev/null", "LOOM_OPENCODE_PATH": "/dev/null",
    ]
    app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
    app.launch()
    defer { app.terminate() }
    app.activate()
    let open = app.buttons["open-terminals"]
    XCTAssertTrue(open.waitForExistence(timeout: 10))
    open.click()
    let window = app.windows.firstMatch
    let new = window.buttons["terminal-new"]
    if !new.waitForExistence(timeout: 3) {
      app.activate()
      open.click()
    }
    XCTAssertTrue(new.waitForExistence(timeout: 10), app.debugDescription)
    new.click()
    let detach = window.buttons["terminal-detach"]
    XCTAssertTrue(detach.waitForExistence(timeout: 8))
    func contents(_ name: String) -> String? {
      try? String(contentsOf: base.appendingPathComponent(name), encoding: .utf8)
    }
    func awaitFile(_ name: String, _ value: String? = nil) -> Bool {
      let condition = NSPredicate { _, _ in
        guard let text = contents(name) else { return false }
        return value == nil || text == value
      }
      return XCTWaiter.wait(
        for: [XCTNSPredicateExpectation(predicate: condition, object: nil)], timeout: 8)
        == .completed
    }
    XCTAssertTrue(awaitFile("terminal.pid"))
    let pid = contents("terminal.pid")
    let display = window.descendants(matching: .any).matching(identifier: "terminal-display")
      .firstMatch
    XCTAssertTrue(display.waitForExistence(timeout: 5), window.debugDescription)
    display.click()
    display.typeText("first\n")
    XCTAssertTrue(
      awaitFile("terminal-input.txt", "first"),
      "input=\(contents("terminal-input.txt") ?? "<none>")\n\(window.debugDescription)")
    app.buttons["section-chat"].click()
    XCTAssertTrue(app.buttons["open-terminals"].waitForExistence(timeout: 5))
    app.buttons["open-terminals"].click()
    if !detach.exists {
      let session = window.buttons.matching(
        NSPredicate(format: "identifier BEGINSWITH 'terminal-session-'")
      ).firstMatch
      XCTAssertTrue(session.waitForExistence(timeout: 6))
      session.click()
    }
    XCTAssertTrue(detach.waitForExistence(timeout: 6))
    display.click()
    display.typeText("reconnected\n")
    XCTAssertTrue(awaitFile("terminal-input.txt", "reconnected"))
    XCTAssertEqual(contents("terminal.pid"), pid)
    window.buttons["结束进程"].click()
    // In the dialog itself: `app.buttons` can also match its copy on the Touch Bar, which cannot
    // be clicked.
    let confirm = window.sheets.buttons["结束"].firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.click()
    let ended = NSPredicate { _, _ in kill(pid_t(pid ?? "") ?? 0, 0) != 0 }
    XCTAssertEqual(
      XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ended, object: nil)], timeout: 8), .completed)
  }
}
