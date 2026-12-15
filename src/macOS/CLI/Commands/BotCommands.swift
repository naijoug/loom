import Foundation
import LoomCore

// `loom bot …`: the resident Loom Bot from the terminal. `bot ask` streams like `agent run`
// and asks in the terminal before edits; tasks run inside loomd on their schedule.

extension CLI {
  func botCommand() async throws -> Int32? {
    guard w.first == "bot", w.count >= 2 else { return nil }
    let id = a.options["--bot"] ?? Bot.defaultID
    switch w[1] {
    case "list":
      let bots = try db.bots()
      if machine { writeLine(try json(bots)); return 0 }
      for b in bots {
        writeLine("\(b.id)  \(b.name)  \(engine(b))  \(b.access.rawValue)  \(b.workspace)")
      }
      return 0
    case "ask":
      db.useEnvironment(await ShellEnvironment.shared.snapshot())
      let words = w.dropFirst(2).joined(separator: " ")
      let question = words.isEmpty ? try a.question() : words
      let bot = try db.openBot(id)
      guard let conversation = bot.conversation else { throw LoomError("Bot has no conversation") }
      let raw = a.options["--timeout-seconds"] ?? "600"
      guard let seconds = Int(raw), (1...1200).contains(seconds) else {
        throw Usage("Timeout must be 1–1200 seconds")
      }
      return try streamTurn(
        db.conversation(conversation), question: question, request: mutationID, seconds: seconds,
        access: accessMode(a, default: bot.access), retryOf: nil)
    case "set":
      var bot = try db.openBot(id)
      if let name = a.options["--name"] { bot.name = name }
      if let name = a.options["--agent"] {
        guard let agent = Agent(rawValue: name == "claude-code" ? "claude" : name) else {
          throw Usage("Unknown agent")
        }
        bot.agent = agent
        if a.options["--model"] == nil { bot.model = nil }
      }
      if let model = a.options["--model"] { bot.model = model.isEmpty ? nil : model }
      if let raw = a.options["--access"] {
        guard let mode = AccessMode(rawValue: raw), AccessMode.chat.contains(mode) else {
          throw Usage("--access must be ask, auto or full")
        }
        bot.access = mode
      }
      bot = try db.saveBot(bot)
      writeLine(machine ? try json(bot) : "\(bot.name) · \(engine(bot)) · \(bot.access.rawValue)")
      return 0
    case "memory", "soul", "user":
      let file = Bot.File(rawValue: w[1]) ?? .memory
      if a.flags.contains("--stdin") {
        let data = try FileHandle.standardInput.readToEnd() ?? Data()
        try db.saveBotFile(id, file, text: String(decoding: data, as: UTF8.self))
        writeLine("Saved \(file.fileName)")
      } else {
        writeLine(try db.botFile(id, file))
      }
      return 0
    case "task":
      return try botTaskCommand(bot: id)
    default:
      throw Usage(help)
    }
  }

  private func botTaskCommand(bot: String) throws -> Int32 {
    guard w.count >= 3 else { throw Usage(help) }
    switch (w[2], w.count) {
    case ("list", 3):
      let tasks = try db.botTasks(bot)
      if machine { writeLine(try json(tasks)); return 0 }
      if tasks.isEmpty { writeLine("No tasks. Add one: loom bot task add --daily 09:00 --title T PROMPT") }
      let format = DateFormatter()
      format.dateFormat = "MM-dd HH:mm"
      for t in tasks {
        let next = t.next.map { format.string(from: Date(timeIntervalSince1970: $0)) } ?? "off"
        let last = t.lastStatus.map { "  last: \($0)" } ?? ""
        writeLine("\(t.id.prefix(8))  \(t.schedule)  next \(next)  \(t.title)\(last)")
      }
      return 0
    case ("add", _):
      let prompt = w.count > 3 ? w.dropFirst(3).joined(separator: " ") : try a.question()
      let schedule: String
      if let every = a.options["--every"] {
        schedule = "every " + every
      } else if let daily = a.options["--daily"] {
        schedule = "daily " + daily
      } else if let days = a.options["--weekdays"] {
        schedule = "weekdays " + days
      } else {
        throw Usage("Choose --every 30m|2h, --daily HH:MM or --weekdays HH:MM")
      }
      let task = try db.saveBotTask(
        BotTask(bot: bot, title: a.options["--title"] ?? String(prompt.prefix(40)), prompt: prompt, schedule: schedule))
      writeLine(machine ? try json(task) : "Added \(task.id.prefix(8)) · \(task.schedule)")
      return 0
    case ("remove", 4), ("run", 4), ("enable", 4), ("disable", 4):
      guard let task = try db.botTasks(bot).first(where: { $0.id.hasPrefix(w[3]) }) else {
        throw LoomError("No task starts with \(w[3])")
      }
      switch w[2] {
      case "remove":
        try db.deleteBotTask(task.id)
        writeLine("Removed \(task.title)")
      case "run":
        let run = try db.runBotTask(task.id)
        writeLine(run == "queued" ? "Queued behind the running turn" : "Started run \(run)")
      default:
        var changed = task
        changed.enabled = w[2] == "enable"
        _ = try db.saveBotTask(changed)
        writeLine((changed.enabled ? "Enabled " : "Disabled ") + task.title)
      }
      return 0
    default:
      throw Usage(help)
    }
  }

  private func engine(_ b: Bot) -> String {
    b.agent == .loom ? "Loom Agent" + (b.model.map { " · " + $0 } ?? "") : b.agent.name + (b.model.map { " · " + $0 } ?? "")
  }
}
