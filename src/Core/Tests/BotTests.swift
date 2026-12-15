import XCTest

@testable import LoomCore

/// Loom Bot: identity and memory files, engines, schedules, and tasks started through loomd.
final class BotTests: XCTestCase {
  var root: URL!
  var db: Store!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    db = try Store(root: root.appendingPathComponent("data"))
    LoomResources.home = root.appendingPathComponent("home")
  }
  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root)
    ModelStream.configuration = .ephemeral
  }

  func testDefaultBotWorkspaceAndCompiledContext() throws {
    XCTAssertEqual(try db.bots().map(\.id), ["loom"])
    let bot = try db.openBot("loom")
    let home = URL(fileURLWithPath: bot.workspace)
    for name in ["SOUL.md", "USER.md", "MEMORY.md", "AGENTS.md", "CLAUDE.md"] {
      XCTAssertTrue(FileManager.default.fileExists(atPath: home.appendingPathComponent(name).path), name)
    }
    let conversation = try db.conversation(XCTUnwrap(bot.conversation))
    XCTAssertEqual(conversation.agent, .loom)
    XCTAssertEqual(try db.projects().first { $0.id == conversation.project }?.path,
      home.standardizedFileURL.resolvingSymlinksInPath().path)
    // Opening again reuses the same conversation.
    XCTAssertEqual(try db.openBot("loom").conversation, bot.conversation)

    try db.saveBotFile("loom", .memory, text: "# Memory\n- 2026-12-15: prefers DeepSeek")
    let agents = try String(contentsOf: home.appendingPathComponent("AGENTS.md"), encoding: .utf8)
    XCTAssertTrue(agents.contains("prefers DeepSeek"))
    XCTAssertTrue(agents.contains("## Persona (SOUL.md)"))
    XCTAssertEqual(agents, try String(contentsOf: home.appendingPathComponent("CLAUDE.md"), encoding: .utf8))
    XCTAssertEqual(try db.botFile("loom", .memory), "# Memory\n- 2026-12-15: prefers DeepSeek")
    XCTAssertThrowsError(try db.saveBotFile("loom", .user, text: String(repeating: "x", count: 70_000)))
  }

  func testEngineChangeStartsNewConversationModelChangeKeepsIt() throws {
    var bot = try db.openBot("loom")
    let first = try XCTUnwrap(bot.conversation)
    bot.model = "relay/fast"
    bot = try db.saveBot(bot)
    XCTAssertEqual(bot.conversation, first)
    XCTAssertEqual(try db.conversation(first).model, "relay/fast")
    try db.saveAgent(.claude, enabled: true, path: "/usr/bin/true", model: nil)
    bot.agent = .claude
    bot.model = nil
    bot = try db.saveBot(bot)
    XCTAssertNil(bot.conversation)
    let second = try XCTUnwrap(db.openBot("loom").conversation)
    XCTAssertNotEqual(second, first)
    XCTAssertEqual(try db.conversation(second).agent, .claude)
    bot.access = .read
    XCTAssertThrowsError(try db.saveBot(bot))
    bot.access = .full
    bot.name = "  "
    XCTAssertThrowsError(try db.saveBot(bot))
  }

  func testSchedules() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    let monday8 = date("2026-12-14T08:00:00Z")
    XCTAssertEqual(try BotSchedule("every 30m").next(after: monday8), monday8.addingTimeInterval(1800))
    XCTAssertEqual(try BotSchedule("Every 2h").next(after: monday8), monday8.addingTimeInterval(7200))
    XCTAssertEqual(try BotSchedule("daily 09:00").next(after: monday8, calendar: calendar), date("2026-12-14T09:00:00Z"))
    XCTAssertEqual(
      try BotSchedule("daily 09:00").next(after: date("2026-12-14T09:00:00Z"), calendar: calendar),
      date("2026-12-15T09:00:00Z"))
    let friday10 = date("2026-12-18T10:00:00Z")
    XCTAssertEqual(try BotSchedule("weekdays 09:00").next(after: friday10, calendar: calendar), date("2026-12-21T09:00:00Z"))
    for bad in ["every 2m", "every", "daily 25:00", "hourly 3", "every 5x"] {
      XCTAssertThrowsError(try BotSchedule(bad), bad)
    }
  }

  func testDueTasksAreClaimedOnce() throws {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let task = try db.saveBotTask(
      BotTask(bot: "loom", title: "Digest", prompt: "Summarize my notes", schedule: "every 30m"), now: start)
    XCTAssertEqual(task.next, start.addingTimeInterval(1800).timeIntervalSince1970)
    XCTAssertTrue(try db.claimDueBotTasks(now: start.addingTimeInterval(60)).isEmpty)
    let later = start.addingTimeInterval(1801)
    XCTAssertEqual(try db.claimDueBotTasks(now: later).map(\.id), [task.id])
    XCTAssertTrue(try db.claimDueBotTasks(now: later).isEmpty, "a due time fires once")
    XCTAssertEqual(try db.botTasks("loom").first?.next, later.addingTimeInterval(1800).timeIntervalSince1970)
    var off = task
    off.enabled = false
    _ = try db.saveBotTask(off, now: later)
    XCTAssertTrue(try db.claimDueBotTasks(now: later.addingTimeInterval(86_400)).isEmpty)
    XCTAssertTrue(task.message.hasPrefix("[定时任务] Digest"))
    XCTAssertThrowsError(try db.saveBotTask(BotTask(bot: "nobody", title: "x", prompt: "y", schedule: "every 1h")))
  }

  func testLoomAgentBotSeesItsMemoryInTheSystemPrompt() throws {
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    try db.saveBotFile("loom", .memory, text: "- The user's cat is called Miso.")
    let bot = try db.openBot("loom")
    ScriptedModelServer.install([ScriptedModelServer.openAIText("Miso.")])
    let turn = try db.send(try XCTUnwrap(bot.conversation), question: "What is my cat called?", access: .ask)
    XCTAssertEqual(turn.status, "completed", turn.detail)
    let system = (ScriptedModelServer.requests[0]["messages"] as! [JSON])[0]["content"] as? String ?? ""
    XCTAssertTrue(system.contains("The user's cat is called Miso."))
    XCTAssertTrue(system.contains("Keep MEMORY.md current"))
  }

  /// End to end through a real loomd: a task started now runs in the bot conversation.
  func testTaskRunsThroughLoomd() throws {
    let base = root.appendingPathComponent("daemon")
    let fakeClaude = root.appendingPathComponent("fake-claude")
    try """
      #!/usr/bin/python3
      import json, sys
      def out(**frame):
          print(json.dumps(frame), flush=True)
      for line in sys.stdin:
          msg = json.loads(line)
          if msg.get("type") == "control_request":
              out(type="control_response", response={"subtype": "success", "request_id": msg["request_id"]})
              continue
          prompt = msg["message"]["content"]
          out(type="result", subtype="success", result="done:" + prompt.splitlines()[0], session_id="s1")
      """.write(to: fakeClaude, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fakeClaude.path)
    let loomd = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("loomd")
    let daemon = Process()
    daemon.executableURL = loomd
    daemon.arguments = ["--profile", base.path]
    daemon.environment = ["PATH": "/usr/bin:/bin", "HOME": root.path, "LOOM_DATA_DIR": base.path]
    daemon.standardOutput = FileHandle.nullDevice
    daemon.standardError = FileHandle.nullDevice
    try daemon.run()
    defer { daemon.terminate() }
    let client = try DaemonClient(base: base)
    let until = Date(timeIntervalSinceNow: 5)
    while Date() < until, (try? client.revisionWithCapabilities().capabilities.contains("bot")) != true {
      Thread.sleep(forTimeInterval: 0.05)
    }
    try client.saveAgent(.claude, enabled: true, path: fakeClaude.path, model: nil)
    var bot = try client.openBot()
    bot.agent = .claude
    bot.access = .ask
    bot = try client.saveBot(bot)
    let task = try client.saveBotTask(
      BotTask(bot: bot.id, title: "Morning check", prompt: "Say hi", schedule: "daily 09:00"))
    XCTAssertNotNil(task.next)
    let run = try client.runBotTask(task.id)
    XCTAssertNotEqual(run, "queued")
    let conversation = try XCTUnwrap(client.openBot().conversation)
    let deadline = Date(timeIntervalSinceNow: 10)
    var turns = [Turn]()
    while Date() < deadline {
      turns = try client.history(conversation)
      if turns.last?.status == "completed" { break }
      Thread.sleep(forTimeInterval: 0.1)
    }
    XCTAssertEqual(turns.last?.answer, "done:[定时任务] Morning check")
    XCTAssertEqual(try client.botTasks().first?.lastRun, run)
    XCTAssertEqual(try client.botFile(bot.id, .soul).contains("Persona"), true)
  }
}
