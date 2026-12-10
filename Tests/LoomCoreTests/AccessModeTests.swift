import XCTest

@testable import LoomCore

final class AccessModeTests: XCTestCase {
  func testWireFieldsStayCompatible() {
    XCTAssertEqual(AccessMode(access: nil, write: false), .read)
    XCTAssertEqual(AccessMode(access: nil, write: true), .ask)
    XCTAssertEqual(AccessMode(access: "auto", write: true), .auto)
    XCTAssertEqual(AccessMode(access: "full", write: false), .full)
    XCTAssertEqual(AccessMode(access: "bogus", write: true), .ask)
    // Earlier native handles were bound to "read" and "write".
    XCTAssertEqual(AccessMode.read.binding, "read")
    XCTAssertEqual(AccessMode.ask.binding, "write")
  }

  func testAgentsOfferAutoOnlyWithAReviewer() {
    XCTAssertTrue(Agent.codex.supports(.auto))
    XCTAssertTrue(Agent.claude.supports(.auto))
    XCTAssertFalse(Agent.opencode.supports(.auto))
    XCTAssertTrue(Agent.opencode.supports(.full))
  }

  func testClaudeArgumentsPerMode() {
    func mode(_ access: AccessMode) -> [String] { Agent.claude.arguments(access: access) }
    func value(_ args: [String], _ flag: String) -> String? {
      args.firstIndex(of: flag).map { args[$0 + 1] }
    }
    XCTAssertEqual(value(mode(.read), "--permission-mode"), "dontAsk")
    XCTAssertEqual(value(mode(.ask), "--permission-mode"), "manual")
    XCTAssertEqual(value(mode(.auto), "--permission-mode"), "auto")
    XCTAssertEqual(value(mode(.full), "--permission-mode"), "bypassPermissions")
    XCTAssertTrue(mode(.auto).contains("--restricted"))
    // Claude Code rejects bypassPermissions in restricted mode.
    XCTAssertFalse(mode(.full).contains("--restricted"))
    XCTAssertEqual(value(mode(.read), "--tools"), "Read,Glob,Grep")
    XCTAssertEqual(value(mode(.full), "--tools"), "Read,Glob,Grep,Edit,Write,Bash")
  }
}
