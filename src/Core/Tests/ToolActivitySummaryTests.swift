import XCTest
import LoomCore

final class ToolActivitySummaryTests: XCTestCase {
  func testParallelCodexCallsKeepFirstSeenOrderAcrossRepeatedCompletions() {
    let first = "commandExecution · item_1"
    let second = "commandExecution · item_2"
    let summary = ToolActivitySummary([first, second, second, first, second, "fileChange · item_3"])
    XCTAssertEqual(summary.entries, [first, second, "fileChange · item_3"])
    XCTAssertEqual(summary.count, 3)
  }

  func testClaudeKeepsToolNameEvenIfResultArrivesFirst() {
    let summary = ToolActivitySummary([
      "Read · tool1", "tool result · tool2", "tool result · tool1", "Bash · tool2",
      "tool result · tool3",
    ])
    XCTAssertEqual(summary.entries, ["Read · tool1", "Bash · tool2", "tool result · tool3"])
    XCTAssertEqual(summary.count, 3)
  }

  func testACPUpdatesTitleInPlaceWithoutLosingItToPlaceholder() {
    let summary = ToolActivitySummary([
      "tool · r1", "Edit · r2", "Read · r1", "Read file.swift · r1", "tool · r1",
    ])
    XCTAssertEqual(summary.entries, ["Read file.swift · r1", "Edit · r2"])
    XCTAssertEqual(summary.count, 2)
  }

  func testLegacyAndOpenCodeLabelsWithoutIDsRemainSeparate() {
    let summary = ToolActivitySummary(["Read · a", "Read", "Read", "tool result · a", "Read · b"])
    XCTAssertEqual(summary.entries, ["Read · a", "Read", "Read", "Read · b"])
    XCTAssertNil(summary.count)
    XCTAssertEqual(ToolActivitySummary([]).count, 0)
  }

  func testAmbiguousOrIncompleteLabelsNeverMerge() {
    for label in [
      "", "Read · ", "Read ·   ", " · id", "Read · one · two", "Read · id\n",
      "Read · abc…", "Read · abc...",
    ] {
      let summary = ToolActivitySummary([label, label])
      XCTAssertEqual(summary.entries, [label, label])
      XCTAssertNil(summary.count)
    }
  }

  func testServiceAndACPTruncationBoundariesDoNotMergeSharedPrefixes() {
    let title = String(repeating: "读", count: 150)
    let service = title + " · " + String(repeating: "x", count: 103)
    let acp = "Read · " + String(repeating: "e\u{301}", count: 80)
    for label in [service, acp] {
      let summary = ToolActivitySummary([label, label])
      XCTAssertEqual(summary.entries, [label, label])
      XCTAssertNil(summary.count)

      let shorter = String(label.dropLast())
      XCTAssertEqual(ToolActivitySummary([shorter, shorter]).count, 1)
    }
  }
}
