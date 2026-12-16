import Foundation

/// Loom Bot: a resident personal assistant built on Loom's agent runtime.
///
/// A bot is an identity (`SOUL.md`), what it knows about the user (`USER.md`), its long-term notes
/// (`MEMORY.md`) and an engine: the Loom Agent through a model provider, or an installed agent.
/// Its chat is an ordinary Loom conversation whose project is the bot's workspace, so approvals,
/// steering, compaction, the queue and notifications all apply unchanged. Before each turn the three
/// files are compiled into `AGENTS.md` and `CLAUDE.md`, which every engine reads natively.
public struct Bot: Codable, Identifiable, Equatable, Sendable {
  public let id: String
  public var name: String
  public var agent: Agent
  /// For the Loom Agent `provider/model`; nil uses the engine's default.
  public var model: String?
  /// Who approves writes and commands, also for scheduled tasks.
  public var access: AccessMode
  /// The conversation the bot currently talks in; nil until first opened.
  public internal(set) var conversation: String?
  /// The bot's home folder (its project directory).
  public internal(set) var workspace: String

  public init(
    id: String, name: String, agent: Agent, model: String? = nil, access: AccessMode = .ask,
    conversation: String? = nil, workspace: String = ""
  ) {
    self.id = id
    self.name = name
    self.agent = agent
    self.model = model
    self.access = access
    self.conversation = conversation
    self.workspace = workspace
  }

  public static let defaultID = "loom"

  /// Files the user edits. `AGENTS.md` / `CLAUDE.md` are generated from them.
  public enum File: String, CaseIterable, Codable, Sendable {
    case soul, user, memory
    public var fileName: String {
      switch self {
      case .soul: "SOUL.md"
      case .user: "USER.md"
      case .memory: "MEMORY.md"
      }
    }
    public var title: String {
      switch self {
      case .soul: "人格"
      case .user: "关于你"
      case .memory: "记忆"
      }
    }
    var starter: String {
      switch self {
      case .soul:
        """
        # Persona

        - Warm, direct and brief. Answer first, then details if they help.
        - Reply in the language the user writes in.
        - Be honest about what you did not check.
        """
      case .user:
        """
        # About the user

        (Nothing yet. Add facts and preferences the user shares.)
        """
      case .memory:
        """
        # Memory

        (Nothing yet. Keep dated bullets of decisions, facts and open threads.)
        """
      }
    }
  }
}

extension Store {
  static let botSchema = [
    """
    CREATE TABLE IF NOT EXISTS bots(id TEXT PRIMARY KEY, name TEXT NOT NULL, agent TEXT NOT NULL,
      model TEXT, access TEXT NOT NULL, conversation TEXT)
    """,
    """
    CREATE TABLE IF NOT EXISTS bot_tasks(id TEXT PRIMARY KEY, bot TEXT NOT NULL REFERENCES bots(id),
      title TEXT NOT NULL, prompt TEXT NOT NULL, schedule TEXT NOT NULL, enabled INTEGER NOT NULL,
      next REAL, lastRun TEXT, lastStatus TEXT, lastAt REAL)
    """,
  ]

  func botHome(_ id: String) -> URL { root.appendingPathComponent("bots").appendingPathComponent(id) }

  private func decodeBot(_ r: [String?]) throws -> Bot {
    guard let id = r[0], let name = r[1], let agent = r[2].flatMap(Agent.init(rawValue:)),
      let access = r[4].flatMap(AccessMode.init(rawValue:))
    else { throw LoomError("Unsupported stored bot") }
    return Bot(
      id: id, name: name, agent: agent, model: r[3], access: access, conversation: r[5],
      workspace: botHome(id).path)
  }

  /// All bots. Listing never writes: until the default "Loom" bot is first opened, saved or
  /// given a task it is returned without a stored row (a write would bump every client's revision).
  public func bots() throws -> [Bot] {
    let stored = try rows("SELECT id,name,agent,model,access,conversation FROM bots ORDER BY rowid").map(decodeBot)
    if stored.isEmpty {
      return [Bot(id: Bot.defaultID, name: "Loom", agent: .loom, workspace: botHome(Bot.defaultID).path)]
    }
    return stored
  }

  /// Store the default bot's row before anything refers to it.
  func ensureBotRow(_ id: String) throws {
    guard id == Bot.defaultID else { return }
    try rows(
      "INSERT OR IGNORE INTO bots VALUES(?,?,?,?,?,NULL)",
      [Bot.defaultID, "Loom", Agent.loom.rawValue, nil, AccessMode.ask.rawValue])
  }

  public func bot(_ id: String) throws -> Bot {
    guard let b = try bots().first(where: { $0.id == id }) else { throw LoomError("没有找到 bot \(id)") }
    return b
  }

  /// The bot that owns this conversation, if any.
  func bot(conversation: String) throws -> Bot? {
    try rows("SELECT id,name,agent,model,access,conversation FROM bots WHERE conversation=?", [conversation])
      .first.map(decodeBot)
  }

  /// Update name, engine, model or access. Changing the engine starts a new conversation (agents are
  /// fixed per conversation); changing only the model keeps it and replays history.
  public func saveBot(_ bot: Bot) throws -> Bot {
    guard bot.id.range(of: #"^[a-z0-9][a-z0-9-]{0,31}\z"#, options: .regularExpression) != nil else {
      throw LoomError("Bot ID 只能用小写字母、数字和连字符。")
    }
    let name = bot.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name.count <= 40 else { throw LoomError("请填写 bot 名称（最多 40 个字符）。") }
    guard bot.agent.supports(bot.access), bot.access != .read else {
      throw LoomError("\(bot.agent.name) 不支持「\(bot.access.rawValue)」权限档。")
    }
    let model = bot.model.flatMap { $0.isEmpty ? nil : $0 }
    try validateModel(model)
    return try transaction {
      let old = try rows("SELECT id,name,agent,model,access,conversation FROM bots WHERE id=?", [bot.id])
        .first.map(decodeBot)
      var conversation = old?.conversation
      if let current = conversation, let old {
        if old.agent != bot.agent {
          conversation = nil
        } else if old.model != model {
          try rows("UPDATE conversations SET model=?,native=NULL WHERE id=?", [model, current])
        }
      }
      try rows(
        """
        INSERT INTO bots VALUES(?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,
          agent=excluded.agent,model=excluded.model,access=excluded.access,conversation=excluded.conversation
        """, [bot.id, name, bot.agent.rawValue, model, bot.access.rawValue, conversation])
      return try self.bot(bot.id)
    }
  }

  /// Make the workspace and the conversation exist; returns the bot with its conversation.
  public func openBot(_ id: String) throws -> Bot {
    try ensureBotRow(id)
    var b = try bot(id)
    let home = botHome(id)
    try FileManager.default.createDirectory(
      at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    for file in Bot.File.allCases {
      let url = home.appendingPathComponent(file.fileName)
      if !FileManager.default.fileExists(atPath: url.path) {
        try file.starter.write(to: url, atomically: true, encoding: .utf8)
      }
    }
    try writeBotContext(b)
    if let c = b.conversation, (try? conversation(c)) != nil { return b }
    let project = try register(home.path).id
    let c = try create(.chat, project: project, agent: b.agent, model: b.model, title: b.name)
    try rows("UPDATE bots SET conversation=? WHERE id=?", [c.id, id])
    b.conversation = c.id
    return b
  }

  public func botFile(_ id: String, _ file: Bot.File) throws -> String {
    _ = try openBot(id)
    return try String(contentsOf: botHome(id).appendingPathComponent(file.fileName), encoding: .utf8)
  }

  public func saveBotFile(_ id: String, _ file: Bot.File, text: String) throws {
    guard text.utf8.count <= 64_000, !text.contains("\0") else {
      throw LoomError("文件太大（最多 64 KB）。")
    }
    let b = try openBot(id)
    try text.write(to: botHome(id).appendingPathComponent(file.fileName), atomically: true, encoding: .utf8)
    try writeBotContext(b)
  }

  /// Compile SOUL/USER/MEMORY and the working rules into AGENTS.md and CLAUDE.md.
  func writeBotContext(_ b: Bot) throws {
    let home = botHome(b.id)
    func read(_ f: Bot.File) -> String {
      let text = (try? String(contentsOf: home.appendingPathComponent(f.fileName), encoding: .utf8)) ?? ""
      return String(text.prefix(24_000)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let text = """
      <!-- Generated by Loom before each turn from SOUL.md, USER.md and MEMORY.md. Edit those files instead. -->
      # \(b.name) · Loom Bot

      You are \(b.name), the user's personal assistant, running in Loom on their Mac. This folder is your home.
      You help with everyday work: answering questions, researching, writing, planning, and acting on files when asked.

      ## How to work
      - Keep MEMORY.md current. When you learn something durable (a decision, a fact, an open thread), add a short dated bullet with Edit; remove what is no longer true. Keep it under about 200 lines.
      - Put facts and preferences about the user in USER.md the same way.
      - Messages that start with "[定时任务]" come from a schedule, not a live person: do the task, then report the result in a few lines.
      - Work outside this folder only when the user asks; name the paths you used.
      - Today is \(ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])).

      ## Persona (SOUL.md)
      \(read(.soul))

      ## About the user (USER.md)
      \(read(.user))

      ## Memory (MEMORY.md)
      \(read(.memory))

      """
    for name in ["AGENTS.md", "CLAUDE.md"] {
      let url = home.appendingPathComponent(name)
      if (try? String(contentsOf: url, encoding: .utf8)) != text {
        try text.write(to: url, atomically: true, encoding: .utf8)
      }
    }
  }

  /// Called by `send`: refresh a bot's generated context so this turn sees its latest memory.
  func refreshBotContext(conversation id: String) {
    guard let b = try? bot(conversation: id) else { return }
    try? writeBotContext(b)
  }
}

extension DaemonClient {
  public func bots() throws -> [Bot] { try rpc("bot.list", requiring: ["bot"]) }
  public func openBot(_ id: String = Bot.defaultID) throws -> Bot {
    try rpc("bot.open", ["id": id, "request": UUID().uuidString], requiring: ["bot"])
  }
  @discardableResult public func saveBot(_ bot: Bot) throws -> Bot {
    try rpc(
      "bot.save",
      ["bot": String(decoding: try JSONEncoder().encode(bot), as: UTF8.self), "request": UUID().uuidString],
      requiring: ["bot"])
  }
  public func botFile(_ id: String, _ file: Bot.File) throws -> String {
    try rpc("bot.file.get", ["id": id, "name": file.rawValue], requiring: ["bot"])
  }
  public func saveBotFile(_ id: String, _ file: Bot.File, text: String) throws {
    let _: Bool = try rpc(
      "bot.file.set", ["id": id, "name": file.rawValue, "text": text, "request": UUID().uuidString],
      requiring: ["bot"])
  }
}
