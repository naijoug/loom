import Foundation

/// A bot's scheduled task: a prompt that loomd sends to the bot's conversation on a schedule.
public struct BotTask: Codable, Identifiable, Equatable, Sendable {
  public let id: String
  public let bot: String
  public var title: String
  public var prompt: String
  /// `every 30m`, `every 2h`, `daily 09:00`, `weekdays 09:00`.
  public var schedule: String
  public var enabled: Bool
  /// Unix time of the next run; nil while disabled.
  public internal(set) var next: Double?
  /// Run ID of the last start and its outcome (`started`, `queued`, or an error).
  public internal(set) var lastRun: String?
  public internal(set) var lastStatus: String?
  public internal(set) var lastAt: Double?

  public init(
    id: String = UUID().uuidString, bot: String, title: String, prompt: String, schedule: String,
    enabled: Bool = true
  ) {
    self.id = id
    self.bot = bot
    self.title = title
    self.prompt = prompt
    self.schedule = schedule
    self.enabled = enabled
  }

  /// The text the bot receives.
  public var message: String { "[定时任务] \(title)\n\n\(prompt)" }
}

/// Parsed schedule. Times are local wall-clock times.
enum BotSchedule: Equatable {
  case every(TimeInterval)
  case daily(hour: Int, minute: Int, weekdaysOnly: Bool)

  init(_ text: String) throws {
    let parts = text.lowercased().split(separator: " ").map(String.init)
    guard parts.count == 2 else { throw Self.invalid }
    switch parts[0] {
    case "every":
      let spec = parts[1]
      guard let unit = spec.last, let n = Double(spec.dropLast()), n > 0 else { throw Self.invalid }
      let seconds: Double =
        switch unit {
        case "m": n * 60
        case "h": n * 3600
        case "d": n * 86_400
        default: throw Self.invalid
        }
      guard seconds >= 300 else { throw LoomError("定时任务的间隔至少 5 分钟。") }
      self = .every(seconds)
    case "daily", "weekdays":
      let hm = parts[1].split(separator: ":").compactMap { Int($0) }
      guard hm.count == 2, (0..<24).contains(hm[0]), (0..<60).contains(hm[1]) else { throw Self.invalid }
      self = .daily(hour: hm[0], minute: hm[1], weekdaysOnly: parts[0] == "weekdays")
    default:
      throw Self.invalid
    }
  }

  static let invalid = LoomError("计划格式：every 30m、every 2h、daily 09:00 或 weekdays 09:00。")

  /// The first run time strictly after `date`.
  func next(after date: Date, calendar: Calendar = .current) -> Date {
    switch self {
    case .every(let seconds):
      return date.addingTimeInterval(seconds)
    case .daily(let hour, let minute, let weekdaysOnly):
      var day = calendar.startOfDay(for: date)
      for _ in 0..<8 {
        if let candidate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
          candidate > date,
          !weekdaysOnly || !calendar.isDateInWeekend(candidate)
        {
          return candidate
        }
        day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
      }
      return date.addingTimeInterval(86_400)
    }
  }
}

extension Store {
  private func decodeTask(_ r: [String?]) -> BotTask {
    var t = BotTask(
      id: r[0]!, bot: r[1]!, title: r[2]!, prompt: r[3]!, schedule: r[4]!, enabled: r[5] == "1")
    t.next = r[6].flatMap(Double.init)
    t.lastRun = r[7]
    t.lastStatus = r[8]
    t.lastAt = r[9].flatMap(Double.init)
    return t
  }
  private static let taskColumns = "id,bot,title,prompt,schedule,enabled,next,lastRun,lastStatus,lastAt"

  public func botTasks(_ bot: String? = nil) throws -> [BotTask] {
    let where_ = bot == nil ? "" : " WHERE bot=?"
    return try rows(
      "SELECT \(Self.taskColumns) FROM bot_tasks\(where_) ORDER BY rowid", bot.map { [$0] } ?? []
    ).map(decodeTask)
  }

  /// Create or update a task; the next run is computed from now.
  public func saveBotTask(_ task: BotTask, now: Date = Date()) throws -> BotTask {
    try ensureBotRow(task.bot)
    _ = try bot(task.bot)
    let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
    let prompt = task.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, title.count <= 80 else { throw LoomError("请填写任务标题（最多 80 个字符）。") }
    guard !prompt.isEmpty, prompt.utf8.count <= 16_000 else { throw LoomError("请填写任务内容（最多 16 KB）。") }
    let schedule = try BotSchedule(task.schedule)
    let next = task.enabled ? schedule.next(after: now).timeIntervalSince1970 : nil
    try rows(
      """
      INSERT INTO bot_tasks(id,bot,title,prompt,schedule,enabled,next) VALUES(?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET title=excluded.title,prompt=excluded.prompt,
        schedule=excluded.schedule,enabled=excluded.enabled,next=excluded.next
      """,
      [task.id, task.bot, title, prompt, task.schedule.lowercased(), task.enabled ? "1" : "0", next.map { String($0) }])
    guard let saved = try botTasks().first(where: { $0.id == task.id }) else { throw LoomError("任务保存失败") }
    return saved
  }

  public func deleteBotTask(_ id: String) throws {
    try rows("DELETE FROM bot_tasks WHERE id=?", [id])
  }

  /// Claim tasks due at `now`: advance each one's next time in the same transaction, so a task
  /// fires once per due time even if loomd restarts or two hosts look at the same profile.
  func claimDueBotTasks(now: Date = Date()) throws -> [BotTask] {
    try transaction {
      let due = try rows(
        "SELECT \(Self.taskColumns) FROM bot_tasks WHERE enabled=1 AND next IS NOT NULL AND next<=?",
        [String(now.timeIntervalSince1970)]
      ).map(decodeTask)
      for t in due {
        let next = (try? BotSchedule(t.schedule))?.next(after: now).timeIntervalSince1970
        try rows("UPDATE bot_tasks SET next=? WHERE id=?", [next.map { String($0) }, t.id])
      }
      return due
    }
  }

  func recordBotTask(_ id: String, run: String?, status: String, at: Date = Date()) throws {
    try rows(
      "UPDATE bot_tasks SET lastRun=?,lastStatus=?,lastAt=? WHERE id=?",
      [run, String(status.prefix(200)), String(at.timeIntervalSince1970), id])
  }
}

extension DaemonClient {
  public func botTasks(_ bot: String? = nil) throws -> [BotTask] {
    try rpc("bot.task.list", bot.map { ["bot": $0] } ?? [:], requiring: ["bot"])
  }
  @discardableResult public func saveBotTask(_ task: BotTask) throws -> BotTask {
    try rpc(
      "bot.task.save",
      ["task": String(decoding: try JSONEncoder().encode(task), as: UTF8.self), "request": UUID().uuidString],
      requiring: ["bot"])
  }
  public func deleteBotTask(_ id: String) throws {
    let _: Bool = try rpc("bot.task.delete", ["id": id, "request": UUID().uuidString], requiring: ["bot"])
  }
  /// Start a task now, outside its schedule. Returns the run ID, or nil when it was queued.
  public func runBotTask(_ id: String) throws -> String {
    try rpc("bot.task.run", ["id": id, "request": UUID().uuidString], requiring: ["bot"])
  }
}
