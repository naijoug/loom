import XCTest
@testable import LoomCore

final class TranscriptAnchorTests: XCTestCase {
  func testSessionSwitchPreservesScrolledUpAnchorAndPinnedStateIndependently() {
    var store = TranscriptAnchorStore()
    let turnsA = ["a1", "a2", "a3", "a4", "a5"]
    let turnsB = ["b1", "b2", "b3"]

    // Open session A -> async history loads -> pinned to bottom.
    XCTAssertEqual(store.selectSession(from: nil, to: "A", loadedTurnIDs: []), .none)
    XCTAssertEqual(
      store.timelinesChanged(session: "A", oldFirstTurnID: nil, newFirstTurnID: "a1", loadedTurnIDs: turnsA),
      .scrollToBottom)
    XCTAssertTrue(store.isFollowing("A"))

    // Layout at bottom, then user scrolls up to turn a2.
    let atBottom = TranscriptMetrics(
      contentHeight: 2000, viewportMinY: 1400, viewportWidth: 720, viewportHeight: 600)
    _ = store.geometryChanged(session: "A", metrics: atBottom, visibleTurnID: "a5", loadedTurnIDs: turnsA)
    XCTAssertTrue(store.isFollowing("A"))

    let scrolledUp = TranscriptMetrics(
      contentHeight: 2000, viewportMinY: 420, viewportWidth: 720, viewportHeight: 600)
    let dirScroll = store.geometryChanged(
      session: "A", metrics: scrolledUp, visibleTurnID: "a2", loadedTurnIDs: turnsA)
    XCTAssertEqual(dirScroll, .none)
    XCTAssertFalse(store.isFollowing("A"))
    XCTAssertEqual(store.anchor(for: "A").anchorTurnID, "a2")

    // Switch to session B -> unseen session pins to bottom once loaded.
    XCTAssertEqual(store.selectSession(from: "A", to: "B", loadedTurnIDs: []), .none)
    XCTAssertEqual(
      store.timelinesChanged(session: "B", oldFirstTurnID: nil, newFirstTurnID: "b1", loadedTurnIDs: turnsB),
      .scrollToBottom)
    XCTAssertTrue(store.isFollowing("B"))

    // Switch back to session A -> must NOT jump to bottom; must restore turn a2 once loaded.
    XCTAssertEqual(store.selectSession(from: "B", to: "A", loadedTurnIDs: []), .none)
    XCTAssertFalse(store.isFollowing("A"))

    // Even if a transient geometry event arrives while history is empty, anchor must survive.
    let emptyPass = TranscriptMetrics(
      contentHeight: 0, viewportMinY: 0, viewportWidth: 720, viewportHeight: 600)
    XCTAssertEqual(
      store.geometryChanged(session: "A", metrics: emptyPass, visibleTurnID: nil, loadedTurnIDs: []),
      .none)
    XCTAssertFalse(store.isFollowing("A"))
    XCTAssertEqual(store.anchor(for: "A").anchorTurnID, "a2")

    // History arrives for A -> restores turn a2 instead of jumping to bottom!
    let restored = store.timelinesChanged(
      session: "A", oldFirstTurnID: nil, newFirstTurnID: "a1", loadedTurnIDs: turnsA)
    XCTAssertEqual(restored, .scrollToTurn("a2", anchorTop: true))
    XCTAssertFalse(store.isFollowing("A"))

    // Session B is still pinned to bottom when returning to it.
    XCTAssertEqual(
      store.selectSession(from: "A", to: "B", loadedTurnIDs: turnsB),
      .scrollToBottom)
    XCTAssertTrue(store.isFollowing("B"))
  }

  func testLoadOlderPrependAnchorsPreviousFirstTurnAcrossLayoutPass() {
    var store = TranscriptAnchorStore()
    let initial = ["t8", "t9", "t10"]
    _ = store.selectSession(from: nil, to: "S", loadedTurnIDs: initial)
    _ = store.geometryChanged(
      session: "S",
      metrics: TranscriptMetrics(contentHeight: 1200, viewportMinY: 600, viewportWidth: 700, viewportHeight: 600),
      visibleTurnID: "t10", loadedTurnIDs: initial)
    // Scroll up near top to click "Load earlier".
    _ = store.geometryChanged(
      session: "S",
      metrics: TranscriptMetrics(contentHeight: 1200, viewportMinY: 20, viewportWidth: 700, viewportHeight: 600),
      visibleTurnID: "t8", loadedTurnIDs: initial)
    XCTAssertFalse(store.isFollowing("S"))

    // Prepend older turns t1...t7 before t8.
    let expanded = ["t1", "t2", "t3", "t4", "t5", "t6", "t7", "t8", "t9", "t10"]
    let prependDir = store.timelinesChanged(
      session: "S", oldFirstTurnID: "t8", newFirstTurnID: "t1", loadedTurnIDs: expanded)
    XCTAssertEqual(prependDir, .scrollToTurn("t8", anchorTop: true))
    XCTAssertFalse(store.isFollowing("S"))

    // Next layout pass reflects grown height -> re-stabilizes anchor on t8 and stays unpinned.
    let afterLayout = TranscriptMetrics(
      contentHeight: 3600, viewportMinY: 20, viewportWidth: 700, viewportHeight: 600)
    let settleDir = store.geometryChanged(
      session: "S", metrics: afterLayout, visibleTurnID: "t1", loadedTurnIDs: expanded)
    XCTAssertEqual(settleDir, .scrollToTurn("t8", anchorTop: true))
    XCTAssertFalse(store.isFollowing("S"))
    XCTAssertEqual(store.anchor(for: "S").anchorTurnID, "t8")
  }

  func testStreamingGrowthFollowsBottomOnlyWhenPinnedAndJumpToLatestResumes() {
    var store = TranscriptAnchorStore()
    let turns = ["t1", "t2"]
    _ = store.selectSession(from: nil, to: "S", loadedTurnIDs: turns)
    let m1 = TranscriptMetrics(contentHeight: 900, viewportMinY: 300, viewportWidth: 700, viewportHeight: 600)
    _ = store.geometryChanged(session: "S", metrics: m1, visibleTurnID: "t2", loadedTurnIDs: turns)

    // Streaming grows content while pinned -> follows bottom.
    let m2 = TranscriptMetrics(contentHeight: 1100, viewportMinY: 300, viewportWidth: 700, viewportHeight: 600)
    XCTAssertEqual(
      store.geometryChanged(session: "S", metrics: m2, visibleTurnID: "t2", loadedTurnIDs: turns),
      .scrollToBottom)
    XCTAssertTrue(store.isFollowing("S"))

    // User scrolls up -> stops following; further growth does NOT pull back to bottom.
    let m3 = TranscriptMetrics(contentHeight: 1100, viewportMinY: 100, viewportWidth: 700, viewportHeight: 600)
    XCTAssertEqual(
      store.geometryChanged(session: "S", metrics: m3, visibleTurnID: "t1", loadedTurnIDs: turns),
      .none)
    XCTAssertFalse(store.isFollowing("S"))

    let m4 = TranscriptMetrics(contentHeight: 1400, viewportMinY: 100, viewportWidth: 700, viewportHeight: 600)
    XCTAssertEqual(
      store.geometryChanged(session: "S", metrics: m4, visibleTurnID: "t1", loadedTurnIDs: turns),
      .none)
    XCTAssertFalse(store.isFollowing("S"))

    // Explicit jump to latest resumes following.
    XCTAssertEqual(store.jumpToLatest(session: "S"), .scrollToBottom)
    XCTAssertTrue(store.isFollowing("S"))
    XCTAssertNil(store.anchor(for: "S").anchorTurnID)
  }

  func testShrinkingReloadKeepsFollowingBottom() {
    var store = TranscriptAnchorStore()
    let turns = ["t1", "t2", "t3"]
    _ = store.selectSession(from: nil, to: "S", loadedTurnIDs: turns)
    let bottom = TranscriptMetrics(contentHeight: 3000, viewportMinY: 2400, viewportWidth: 720, viewportHeight: 600)
    _ = store.geometryChanged(session: "S", metrics: bottom, visibleTurnID: "t3", loadedTurnIDs: turns)
    // A reload re-estimates lazy rows: content shrinks and AppKit clamps the offset.
    let clamped = TranscriptMetrics(contentHeight: 1800, viewportMinY: 1100, viewportWidth: 720, viewportHeight: 600)
    XCTAssertEqual(
      store.geometryChanged(session: "S", metrics: clamped, visibleTurnID: "t2", loadedTurnIDs: turns),
      .scrollToBottom)
    XCTAssertTrue(store.isFollowing("S"))
    // Scrolling up with unchanged content still stops following.
    let up = TranscriptMetrics(contentHeight: 1800, viewportMinY: 400, viewportWidth: 720, viewportHeight: 600)
    _ = store.geometryChanged(session: "S", metrics: up, visibleTurnID: "t1", loadedTurnIDs: turns)
    XCTAssertFalse(store.isFollowing("S"))
  }

  func testTopmostVisibleTurnSelectionAndSessionEvictionBound() {
    let visible = TranscriptAnchorStore.topmostVisibleTurnID(
      frames: [
        "t1": (minY: -300, maxY: -10),
        "t2": (minY: -20, maxY: 180),
        "t3": (minY: 200, maxY: 450),
      ],
      orderedTurnIDs: ["t1", "t2", "t3"])
    XCTAssertEqual(visible, "t2")

    var bounded = TranscriptAnchorStore(maxSessions: 2)
    _ = bounded.selectSession(from: nil, to: "s1", loadedTurnIDs: ["a"])
    _ = bounded.selectSession(from: "s1", to: "s2", loadedTurnIDs: ["b"])
    _ = bounded.selectSession(from: "s2", to: "s3", loadedTurnIDs: ["c"])
    XCTAssertEqual(bounded.sessionCount, 2)
  }

  func testRevealPointsAtLoadedTurnAndStopsFollowing() {
    var store = TranscriptAnchorStore()
    XCTAssertEqual(store.reveal(session: "a", turnID: "old", loadedTurnIDs: ["new"]), .none)
    XCTAssertEqual(
      store.reveal(session: "a", turnID: "old", loadedTurnIDs: ["old", "new"]),
      .scrollToTurn("old", anchorTop: true))
    XCTAssertFalse(store.isFollowing("a"))
  }

  func testReportsOpenAtTheirBeginningUntilTheyWereRead() {
    var store = TranscriptAnchorStore()
    XCTAssertTrue(store.firstOpening("R"))
    XCTAssertFalse(store.firstOpening("R"))
    XCTAssertTrue(store.firstOpening("other"))
    // Left while it was still being written: the finished answer is new to the reader.
    store.leftUnfinished("R")
    XCTAssertTrue(store.firstOpening("R"))
  }
}
