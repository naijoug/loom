import Foundation
import XCTest
@testable import LoomCore

final class TurnQueueTests: XCTestCase {
  private var root: URL!
  private var db: Store!
  private var projectID: String!
  private var chatID: String!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    db = try Store(root: root.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    projectID = try db.register(root.path).id
    try db.saveAgent(.claude, enabled: true, path: "/usr/bin/true", model: "sonnet")
    chatID = try db.create(.chat, project: projectID, agent: .claude).id
  }

  override func tearDownWithError() throws {
    db = nil
    try? FileManager.default.removeItem(at: root)
  }

  func testEnqueueEditCancelOrderAndIdempotency() throws {
    let q1 = try db.enqueueTurn(chatID, question: "First queued", request: "req-1", access: .ask)
    let q2 = try db.enqueueTurn(chatID, question: "Second queued", request: "req-2", access: .auto)
    let q3 = try db.enqueueTurn(
      chatID, question: "Third queued", request: "req-3", access: .ask,
      attachments: ["src/App.swift", "src/App.swift"])

    XCTAssertEqual([q1.position, q2.position, q3.position], [1, 2, 3])
    XCTAssertEqual(q3.attachments, ["src/App.swift"])

    // Idempotent retry with same request returns the exact same entry.
    let retry1 = try db.enqueueTurn(chatID, question: "First queued", request: "req-1", access: .ask)
    XCTAssertEqual(retry1.id, q1.id)
    XCTAssertEqual(try db.queuedTurns(chatID).count, 3)

    // Reusing request ID with different question must fail.
    XCTAssertThrowsError(
      try db.enqueueTurn(chatID, question: "Mutated", request: "req-1", access: .ask))

    // Edit second item: preserves id and position, updates text & attachments.
    let edited = try db.updateQueuedTurn(
      q2.id, question: "Second edited", access: .ask, attachments: ["README.md"])
    XCTAssertEqual(edited.id, q2.id)
    XCTAssertEqual(edited.position, 2)
    XCTAssertEqual(edited.question, "Second edited")
    XCTAssertEqual(edited.access, .ask)
    XCTAssertEqual(edited.attachments, ["README.md"])

    // Cancel third item: returns removed entry for optional recall.
    let removed = try db.cancelQueuedTurn(q3.id)
    XCTAssertEqual(removed.id, q3.id)
    XCTAssertEqual(removed.question, "Third queued")

    let remaining = try db.queuedTurns(chatID)
    XCTAssertEqual(remaining.map(\.question), ["First queued", "Second edited"])

    // Research stays strictly read-only.
    let research = try db.create(.research, project: projectID, agent: .claude)
    XCTAssertThrowsError(
      try db.enqueueTurn(research.id, question: "Write?", access: .ask))
    let researchQueued = try db.enqueueTurn(research.id, question: "Read only")
    XCTAssertEqual(researchQueued.access, .read)

    // Traversal attachments are rejected.
    XCTAssertThrowsError(
      try db.enqueueTurn(chatID, question: "Bad ref", attachments: ["../secret.txt"]))
    XCTAssertThrowsError(
      try db.enqueueTurn(chatID, question: "Bad abs", attachments: ["/etc/passwd"]))
  }

  func testFullPermissionIsNeverPersistedAcrossEnqueueUpdateAndRestart() throws {
    let queued = try db.enqueueTurn(chatID, question: "Run carefully", request: "full-1", access: .full)
    XCTAssertEqual(queued.access, .ask, "Queued turn must downgrade .full to .ask")
    XCTAssertEqual(queued.notice, Store.fullDowngradeNotice)

    // Verify raw SQLite column NEVER contains 'full'.
    let rawAccess = try db.rows("SELECT access FROM queued_turns WHERE id=?", [queued.id]).first?[0]
    XCTAssertEqual(rawAccess, "ask")

    // SQLite CHECK constraint itself must reject writing 'full' directly.
    XCTAssertThrowsError(
      try db.rows(
        """
        INSERT INTO queued_turns(
          id,conversation,position,question,attachments,access,
          expectedModel,nextModel,modelSpecified,request,state,notice,createdAt,updatedAt
        ) VALUES('direct',?,99,'q','[]','full',NULL,NULL,0,'direct-req','queued',NULL,0,0)
        """, [chatID]))

    // Updating an existing item with `.full` also downgrades and never persists `.full`.
    let updated = try db.updateQueuedTurn(queued.id, question: "Updated carefully", access: .full)
    XCTAssertEqual(updated.access, .ask)
    let rawAfterUpdate = try db.rows("SELECT access FROM queued_turns WHERE id=?", [queued.id]).first?[0]
    XCTAssertEqual(rawAfterUpdate, "ask")

    // Reopen Store (simulate daemon restart) and reconcile.
    let reopened = try Store(root: db.root, databaseName: "runtime.sqlite")
    try reopened.reconcileQueueOnStartup()
    let afterRestart = try reopened.queuedTurns(chatID)
    XCTAssertEqual(afterRestart.count, 1)
    XCTAssertEqual(afterRestart[0].access, .ask)
    XCTAssertEqual(afterRestart[0].state, .paused)
  }

  func testRestartReconciliationDropsAlreadyAdmittedAndPausesRemaining() throws {
    let admitted = try db.enqueueTurn(chatID, question: "Already started", request: "req-done")
    let inflight = try db.enqueueTurn(chatID, question: "Mid dispatch", request: "req-mid")
    let waiting = try db.enqueueTurn(chatID, question: "Waiting", request: "req-wait")

    // Simulate admitted item already existing in turns table and inflight item in dispatching state.
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES('t-done',?,?,?,'completed')",
      [chatID, admitted.request, admitted.question])
    try db.rows("UPDATE queued_turns SET state='dispatching' WHERE id=?", [inflight.id])

    let reopened = try Store(root: db.root, databaseName: "runtime.sqlite")
    try reopened.reconcileQueueOnStartup()

    let remaining = try reopened.queuedTurns(chatID)
    XCTAssertEqual(remaining.map(\.id), [inflight.id, waiting.id])
    XCTAssertTrue(remaining.allSatisfy { $0.state == .paused })
    XCTAssertTrue(remaining.allSatisfy { $0.notice?.contains(Store.restartPausedNotice) == true })
  }

  func testClaimValidationPausesInvalidHeadWithoutSkippingFIFO() throws {
    let staleModel = ChatModelChange(expected: "wrong-old-model", target: "opus")
    let first = try db.enqueueTurn(
      chatID, question: "First stale model", request: "stale-1", access: .ask,
      modelChange: staleModel)
    let second = try db.enqueueTurn(
      chatID, question: "Second valid", request: "valid-2", access: .ask)

    // Claiming fails validation on head -> pauses head and does NOT jump to second.
    XCTAssertNil(try db.claimNextQueuedTurn(chatID))
    let afterFirstAttempt = try db.queuedTurns(chatID)
    XCTAssertEqual(afterFirstAttempt[0].id, first.id)
    XCTAssertEqual(afterFirstAttempt[0].state, .paused)
    XCTAssertNotNil(afterFirstAttempt[0].notice)
    XCTAssertEqual(afterFirstAttempt[1].state, .queued)

    // Subsequent claim still respects paused head.
    XCTAssertNil(try db.claimNextQueuedTurn(chatID))

    // Cancel paused head -> now second can be claimed exactly once.
    _ = try db.cancelQueuedTurn(first.id)
    let claimed = try XCTUnwrap(try db.claimNextQueuedTurn(chatID))
    XCTAssertEqual(claimed.id, second.id)
    XCTAssertEqual(claimed.state, .dispatching)

    // Single consumer: second claim while dispatching returns nil; editing/cancelling blocked.
    XCTAssertNil(try db.claimNextQueuedTurn(chatID))
    XCTAssertThrowsError(try db.updateQueuedTurn(second.id, question: "Too late"))
    XCTAssertThrowsError(try db.cancelQueuedTurn(second.id))

    // Admission completion removes it cleanly.
    try db.completeQueuedTurnAdmission(second.id)
    XCTAssertTrue(try db.queuedTurns(chatID).isEmpty)
  }

  func testDaemonHostAutoDispatchEditCancelAndStopPauseEndToEnd() throws {
    let daemonBase = root.appendingPathComponent("daemon-e2e")
    let workspaceDir = root.appendingPathComponent("workspace")
    try FileManager.default.createDirectory(at: workspaceDir, withIntermediateDirectories: true)

    // Minimal fake Claude CLI supporting stream-json with controllable timing and permission mode echo.
    let fakeClaude = root.appendingPathComponent("fake-claude")
    let script = """
      #!/usr/bin/python3
      import json, sys, time
      mode = "default"
      if "--permission-mode" in sys.argv:
          mode = sys.argv[sys.argv.index("--permission-mode") + 1]
      def out(**frame):
          print(json.dumps(frame), flush=True)
      for line in sys.stdin:
          msg = json.loads(line)
          if msg.get("type") == "control_request":
              out(type="control_response", response={"subtype": "success", "request_id": msg["request_id"]})
              if msg["request"]["subtype"] == "interrupt":
                  sys.exit(0)
              continue
          prompt = msg["message"]["content"]
          if "SLOW_COMPLETE" in prompt:
              time.sleep(0.35)
          elif "WAIT_FOR_STOP" in prompt:
              time.sleep(5.0)
          reply = f"echo:{prompt.splitlines()[-1]}|mode={mode}"
          out(type="stream_event", event={"type": "content_block_delta", "delta": {"type": "text_delta", "text": reply}}, session_id="s1")
          out(type="result", subtype="success", result=reply, session_id="s1")
      """
    try script.write(to: fakeClaude, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fakeClaude.path)

    let loomdURL = Bundle(for: Self.self).bundleURL
      .deletingLastPathComponent()
      .appendingPathComponent("loomd")
    XCTAssertTrue(
      FileManager.default.isExecutableFile(atPath: loomdURL.path),
      "Expected loomd executable alongside test bundle at \(loomdURL.path)")

    func launchDaemon() throws -> Process {
      let proc = Process()
      proc.executableURL = loomdURL
      proc.arguments = ["--profile", daemonBase.path]
      proc.environment = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "HOME": root.path,
        "LOOM_DATA_DIR": daemonBase.path,
      ]
      proc.standardInput = FileHandle.nullDevice
      proc.standardOutput = FileHandle.nullDevice
      proc.standardError = Pipe()
      try proc.run()
      return proc
    }

    var daemon = try launchDaemon()
    defer {
      if daemon.isRunning {
        daemon.terminate()
        daemon.waitUntilExit()
      }
    }

    let client = try DaemonClient(base: daemonBase)
    func waitForDaemon() {
      let readyDeadline = Date(timeIntervalSinceNow: 5)
      var ready = false
      while Date() < readyDeadline {
        if (try? client.revisionWithCapabilities().capabilities.contains("chatQueue")) == true {
          ready = true
          break
        }
        Thread.sleep(forTimeInterval: 0.05)
      }
      XCTAssertTrue(ready, "Daemon with chatQueue capability did not start in time")
    }
    waitForDaemon()

    try client.saveAgent(.claude, enabled: true, path: fakeClaude.path, model: nil)
    let project = try client.register(workspaceDir.path)
    let conv = try client.create(.chat, project: project.id, agent: .claude)

    // 1. Start a slow active turn.
    _ = try client.start(conv.id, question: "SLOW_COMPLETE", access: .ask, interactive: true)

    // 2. While running, enqueue 3 messages (first with .full -> must downgrade to .ask),
    //    edit #2, remove #3, and verify idempotent replay of #1.
    let q1 = try client.enqueueTurn(
      conv.id, question: "Q1_FROM_FULL", request: "e2e-q1", access: .full, interactive: true)
    XCTAssertEqual(q1.access, .ask)
    let q1Replay = try client.enqueueTurn(
      conv.id, question: "Q1_FROM_FULL", request: "e2e-q1", access: .full, interactive: true)
    XCTAssertEqual(q1Replay.id, q1.id)

    let q2 = try client.enqueueTurn(
      conv.id, question: "Q2_ORIGINAL", request: "e2e-q2", access: .ask, interactive: true)
    let q3 = try client.enqueueTurn(
      conv.id, question: "Q3_REMOVE", request: "e2e-q3", access: .ask, interactive: true)

    let q2Edited = try client.updateQueuedTurn(q2.id, question: "Q2_EDITED", interactive: true)
    XCTAssertEqual(q2Edited.question, "Q2_EDITED")
    let q3Cancelled = try client.cancelQueuedTurn(q3.id)
    XCTAssertEqual(q3Cancelled.question, "Q3_REMOVE")

    // 3. Wait for all 3 turns (SLOW_COMPLETE -> Q1_FROM_FULL -> Q2_EDITED) to auto-dispatch and finish.
    let finishDeadline = Date(timeIntervalSinceNow: 10)
    var turns = [Turn]()
    while Date() < finishDeadline {
      turns = try client.history(conv.id)
      let remaining = try client.queuedTurns(conv.id)
      if turns.count == 3 && turns.allSatisfy({ $0.status == "completed" }) && remaining.isEmpty {
        break
      }
      Thread.sleep(forTimeInterval: 0.05)
    }
    XCTAssertEqual(turns.map(\.question), ["SLOW_COMPLETE", "Q1_FROM_FULL", "Q2_EDITED"])
    XCTAssertEqual(turns.map(\.status), ["completed", "completed", "completed"])
    XCTAssertTrue(try client.queuedTurns(conv.id).isEmpty)
    // Verify Q1 did NOT execute with bypassPermissions (Full).
    XCTAssertFalse(turns[1].answer.contains("bypassPermissions"))

    // 4. Start a turn, queue a follow-up, then STOP the active turn:
    //    follow-up must NOT auto-dispatch and must remain paused with intact text.
    let run4 = try client.start(conv.id, question: "WAIT_FOR_STOP", access: .ask, interactive: true)
    let afterStop = try client.enqueueTurn(
      conv.id, question: "HOLD_AFTER_STOP", request: "e2e-q4", access: .ask, interactive: true)
    try client.stop(run4)

    let stopDeadline = Date(timeIntervalSinceNow: 6)
    while Date() < stopDeadline {
      let currentTurns = try client.history(conv.id)
      if currentTurns.last?.id == run4 && currentTurns.last?.status == "cancelled" {
        break
      }
      Thread.sleep(forTimeInterval: 0.05)
    }
    Thread.sleep(forTimeInterval: 0.2)
    let pausedQueue = try client.queuedTurns(conv.id)
    XCTAssertEqual(pausedQueue.count, 1)
    XCTAssertEqual(pausedQueue[0].id, afterStop.id)
    XCTAssertEqual(pausedQueue[0].question, "HOLD_AFTER_STOP")
    XCTAssertEqual(pausedQueue[0].state, .paused)
    XCTAssertEqual(try client.history(conv.id).count, 4, "Paused item must not auto-dispatch after stop")

    // 5. Explicitly resuming the queue dispatches HOLD_AFTER_STOP and completes it.
    _ = try client.resumeQueue(conv.id, interactive: true)
    let resumeDeadline = Date(timeIntervalSinceNow: 6)
    while Date() < resumeDeadline {
      let currentTurns = try client.history(conv.id)
      if currentTurns.count == 5 && currentTurns.last?.status == "completed" {
        break
      }
      Thread.sleep(forTimeInterval: 0.05)
    }
    let finalTurns = try client.history(conv.id)
    XCTAssertEqual(finalTurns.count, 5)
    XCTAssertEqual(finalTurns.last?.question, "HOLD_AFTER_STOP")
    XCTAssertEqual(finalTurns.last?.status, "completed")
    XCTAssertTrue(try client.queuedTurns(conv.id).isEmpty)

    // 6. Enqueue with .full (deferred), restart loomd, and verify it comes back paused with .ask.
    let beforeRestart = try client.enqueueTurn(
      conv.id, question: "SURVIVE_RESTART", request: "e2e-q5", access: .full,
      interactive: true, deferDispatch: true)
    XCTAssertEqual(beforeRestart.access, .ask)
    daemon.terminate()
    daemon.waitUntilExit()

    daemon = try launchDaemon()
    waitForDaemon()

    let afterRestart = try client.queuedTurns(conv.id)
    XCTAssertEqual(afterRestart.count, 1)
    XCTAssertEqual(afterRestart[0].id, beforeRestart.id)
    XCTAssertEqual(afterRestart[0].access, .ask)
    XCTAssertEqual(afterRestart[0].state, .paused)
    XCTAssertEqual(try client.history(conv.id).count, 5, "Restart must not auto-dispatch queued turns")
  }
}
