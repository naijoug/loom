import Foundation

/// loomd's bot methods and the scheduler that starts due bot tasks.
extension DaemonHost {
  /// `bot.*` reads; nil when the method is not a bot read.
  func dispatchBotRead(_ method: String, _ p: Fields) throws -> Any? {
    switch method {
    case "bot.list": return try wireValue(db.bots())
    case "bot.file.get":
      guard let file = Bot.File(rawValue: try p.field("name")) else { throw LoomError("Unknown bot file") }
      return try db.botFile(p.field("id"), file)
    case "bot.task.list": return try wireValue(db.botTasks(p["bot"]))
    default: return nil
    }
  }

  /// `bot.*` writes, run under the command lock with an idempotency receipt.
  func dispatchBotWrite(_ method: String, _ p: Fields) throws -> Any? {
    switch method {
    case "bot.open": return try wireValue(db.openBot(p.field("id")))
    case "bot.save":
      let bot = try JSONDecoder().decode(Bot.self, from: Data(p.field("bot").utf8))
      return try wireValue(db.saveBot(bot))
    case "bot.file.set":
      guard let file = Bot.File(rawValue: try p.field("name")) else { throw LoomError("Unknown bot file") }
      try db.saveBotFile(p.field("id"), file, text: p["text"] ?? "")
      return true
    case "bot.task.save":
      let task = try JSONDecoder().decode(BotTask.self, from: Data(p.field("task").utf8))
      return try wireValue(db.saveBotTask(task))
    case "bot.task.delete":
      try db.deleteBotTask(p.field("id"))
      return true
    default: return nil
    }
  }

  /// `bot.task.run`, outside any transaction; the caller holds `commands`.
  func runBotTaskRequest(_ p: Fields) throws -> String {
    if let found = try receipt("bot.task.run", p) as? String { return found }
    let id = try p.field("id")
    guard let task = try db.botTasks().first(where: { $0.id == id }) else { throw LoomError("Unknown task") }
    let result = try startBotTaskLocked(task)
    try remember("bot.task.run", p, result)
    return result
  }

  /// Check for due tasks every 30 seconds.
  func startBotScheduler() {
    let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
    timer.schedule(deadline: .now() + 5, repeating: 30, leeway: .seconds(5))
    timer.setEventHandler { [weak self] in self?.runDueBotTasks() }
    timer.resume()
    botTimer = timer
  }

  func runDueBotTasks(now: Date = Date()) {
    guard !isClosing, let due = try? db.claimDueBotTasks(now: now), !due.isEmpty else { return }
    for task in due {
      commands.withLock {
        // Not `isClosing`: it takes `commands` again and would hang loomd.
        guard !restart.closing else {
          try? db.recordBotTask(task.id, run: nil, status: "skipped: daemon closing")
          return
        }
        do {
          _ = try startBotTaskLocked(task)
        } catch {
          try? db.recordBotTask(task.id, run: nil, status: "failed: " + error.localizedDescription)
        }
      }
    }
  }

  /// Start a task in its bot's conversation, or queue it behind the running turn. The caller
  /// holds `commands`. Returns the run ID, or "queued".
  func startBotTaskLocked(_ task: BotTask) throws -> String {
    let bot = try db.openBot(task.bot)
    guard let conversation = bot.conversation else { throw LoomError("Bot has no conversation") }
    if conversationRuns[conversation] != nil {
      try db.enqueueTurn(conversation, question: task.message, access: bot.access)
      try db.recordBotTask(task.id, run: nil, status: "queued")
      return "queued"
    }
    let started = launchTurn(
      conversation: conversation, question: task.message,
      request: "bot-task:" + task.id + ":" + UUID().uuidString, access: bot.access, timeout: TurnLimit.standard,
      retryOf: nil, modelChange: nil, interactive: false,
      env: lastEnvironment[conversation] ?? latestEnvironment, queuedID: nil, onAdmitted: nil)
    let run = try started.wait()
    try db.recordBotTask(task.id, run: run, status: "started")
    return run
  }
}
