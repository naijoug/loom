import Foundation

/// Tokens and cost one turn used, as the agent reported them. Every field is optional:
/// an agent that does not report a value leaves it empty, and Loom never estimates it.
/// `input` counts every prompt token, `cached` the part read from cache and `cacheWrite`
/// the part written to it, so `cached + cacheWrite <= input` for every agent.
public struct TurnUsage: Codable, Equatable, Sendable {
  public var input, cached, cacheWrite, output, reasoning: Int?
  /// Prompt size of the turn's last model request, against the model's window.
  public var context, contextWindow: Int?
  /// Cost in millionths of a US dollar.
  public var costMicros: Int?
  public init(
    input: Int? = nil, cached: Int? = nil, cacheWrite: Int? = nil, output: Int? = nil,
    reasoning: Int? = nil, context: Int? = nil, contextWindow: Int? = nil, costMicros: Int? = nil
  ) {
    self.input = input
    self.cached = cached
    self.cacheWrite = cacheWrite
    self.output = output
    self.reasoning = reasoning
    self.context = context
    self.contextWindow = contextWindow
    self.costMicros = costMicros
  }
  public var isEmpty: Bool { self == TurnUsage() }
  /// Count fields of `self` minus `base`, for agents that report running totals.
  func since(_ base: TurnUsage) -> TurnUsage {
    func diff(_ x: Int?, _ y: Int?) -> Int? { x.map { max(0, $0 - (y ?? 0)) } }
    return TurnUsage(
      input: diff(input, base.input), cached: diff(cached, base.cached),
      cacheWrite: diff(cacheWrite, base.cacheWrite), output: diff(output, base.output),
      reasoning: diff(reasoning, base.reasoning), context: context, contextWindow: contextWindow,
      costMicros: diff(costMicros, base.costMicros))
  }
  /// Codex `TokenUsageBreakdown`: input already includes the cached part.
  static func codex(_ j: [String: Any]?) -> TurnUsage? {
    guard let j else { return nil }
    func n(_ key: String) -> Int? { (j[key] as? NSNumber)?.intValue }
    return TurnUsage(
      input: n("inputTokens"), cached: n("cachedInputTokens"),
      cacheWrite: n("cacheWriteInputTokens"), output: n("outputTokens"),
      reasoning: n("reasoningOutputTokens"))
  }
  /// Claude `usage`: input excludes cache reads and writes, so they are added back.
  static func claude(_ j: [String: Any]?) -> TurnUsage? {
    guard let j else { return nil }
    func n(_ key: String) -> Int? { (j[key] as? NSNumber)?.intValue }
    let parts = [n("input_tokens"), n("cache_read_input_tokens"), n("cache_creation_input_tokens")]
    let input = parts.allSatisfy { $0 == nil } ? nil : parts.reduce(0) { $0 + ($1 ?? 0) }
    let details = j["output_tokens_details"] as? [String: Any]
    return TurnUsage(
      input: input, cached: n("cache_read_input_tokens"),
      cacheWrite: n("cache_creation_input_tokens"), output: n("output_tokens"),
      reasoning: (details?["thinking_tokens"] as? NSNumber)?.intValue)
  }
  /// Adds the counts of two turns; context keeps the later turn's value.
  public static func + (a: TurnUsage, b: TurnUsage) -> TurnUsage {
    func sum(_ x: Int?, _ y: Int?) -> Int? { x == nil && y == nil ? nil : (x ?? 0) + (y ?? 0) }
    return TurnUsage(
      input: sum(a.input, b.input), cached: sum(a.cached, b.cached),
      cacheWrite: sum(a.cacheWrite, b.cacheWrite), output: sum(a.output, b.output),
      reasoning: sum(a.reasoning, b.reasoning), context: b.context ?? a.context,
      contextWindow: b.contextWindow ?? a.contextWindow,
      costMicros: sum(a.costMicros, b.costMicros))
  }
}

/// When a turn ran and what it used. Turns recorded before this table existed have none.
public struct TurnMetrics: Codable, Equatable, Sendable {
  /// Unix seconds.
  public let started: Double
  public let finished: Double?
  public let usage: TurnUsage
  public var duration: Double? { finished.map { max(0, $0 - started) } }
}

/// Why a turn failed, so clients can name the cause and offer the matching fix.
/// Cancelled, timed-out and interrupted turns have their own status and no kind.
public enum ErrorKind: String, Codable, CaseIterable, Sendable {
  case notLoggedIn, auth, quota, network, missingCLI, outdatedCLI, model, emptyAnswer, agent

  /// Maps a stored failure message to its kind. Messages come from `safeDiagnostic`
  /// categories or from Loom itself, never from answer text.
  public static func of(_ detail: String) -> ErrorKind {
    let rules: [(String, ErrorKind)] = [
      (Diagnostic.notLoggedIn, .notLoggedIn), (Diagnostic.auth, .auth), (Diagnostic.quota, .quota),
      (Diagnostic.network, .network), (Diagnostic.missingCLI, .missingCLI),
      (Diagnostic.outdatedCLI, .outdatedCLI), (Diagnostic.model, .model),
      ("Agent returned an empty answer", .emptyAnswer), ("Cannot find ", .missingCLI),
      ("Invalid model identifier", .model),
    ]
    return rules.first { detail.contains($0.0) }?.1 ?? .agent
  }
}

/// The fixed English categories `safeDiagnostic` stores instead of third-party text.
enum Diagnostic {
  static let notLoggedIn = "Agent is not logged in"
  static let auth = "Agent authentication or access failed"
  static let quota = "Agent quota or rate limit reached"
  static let network = "Agent connection unavailable"
  static let missingCLI = "Agent CLI or its runtime was not found"
  static let outdatedCLI = "Agent CLI version is not supported"
  static let model = "Model is unavailable"
  static let generic = "Agent reported an error"
  /// Categories precise enough to fail a turn when the agent exits without a protocol error.
  static let specific: Set<String> = [
    notLoggedIn, auth, quota, network, missingCLI, outdatedCLI, model,
  ]
}

extension Store {
  func migrateTurnMetrics() throws {
    func needsMigration() throws -> Bool {
      try rows("SELECT 1 FROM sqlite_master WHERE type='table' AND name='turn_metrics'").isEmpty
    }
    guard try needsMigration() else { return }
    try transaction {
      guard try needsMigration() else { return }
      try rows(
        """
        CREATE TABLE turn_metrics(turn TEXT PRIMARY KEY REFERENCES turns(id),
        started REAL NOT NULL, finished REAL, input INTEGER, cached INTEGER, cacheWrite INTEGER,
        output INTEGER, reasoning INTEGER, context INTEGER, contextWindow INTEGER,
        costMicros INTEGER, errorKind TEXT)
        """)
    }
  }
  /// Call inside the transaction that inserts the turn.
  func startMetrics(_ turn: String, at time: Double = Date().timeIntervalSince1970) throws {
    try rows("INSERT INTO turn_metrics(turn,started) VALUES(?,?)", [turn, String(time)])
  }
  /// Replaces the fields the agent reported; fields it left empty keep their value.
  func recordUsage(_ turn: String, _ u: TurnUsage) throws {
    let values = [u.input, u.cached, u.cacheWrite, u.output, u.reasoning, u.context, u.contextWindow,
      u.costMicros].map { $0.map(String.init) }
    try rows(
      """
      UPDATE turn_metrics SET input=COALESCE(?1,input),cached=COALESCE(?2,cached),
      cacheWrite=COALESCE(?3,cacheWrite),output=COALESCE(?4,output),
      reasoning=COALESCE(?5,reasoning),context=COALESCE(?6,context),
      contextWindow=COALESCE(?7,contextWindow),costMicros=COALESCE(?8,costMicros) WHERE turn=?9
      """, values + [turn])
  }
  /// Call inside the transaction that writes the turn's final status.
  func finishMetrics(
    _ turn: String, errorKind: ErrorKind?, at time: Double = Date().timeIntervalSince1970
  ) throws {
    try rows(
      "UPDATE turn_metrics SET finished=?,errorKind=? WHERE turn=?",
      [String(time), errorKind?.rawValue, turn])
  }
  func metrics(_ turn: String) throws -> (TurnMetrics?, ErrorKind?) {
    guard
      let r = try rows(
        """
        SELECT started,finished,input,cached,cacheWrite,output,reasoning,context,contextWindow,
        costMicros,errorKind FROM turn_metrics WHERE turn=?
        """, [turn]
      ).first, let started = r[0].flatMap(Double.init)
    else { return (nil, nil) }
    let n = r[2...9].map { $0.flatMap { Int($0) } }
    let usage = TurnUsage(
      input: n[0], cached: n[1], cacheWrite: n[2], output: n[3], reasoning: n[4], context: n[5],
      contextWindow: n[6], costMicros: n[7])
    return (
      TurnMetrics(started: started, finished: r[1].flatMap(Double.init), usage: usage),
      r[10].flatMap(ErrorKind.init(rawValue:))
    )
  }
}

extension TurnUsage {
  /// "12.4k", "1.2M"; plain below a thousand.
  public static func count(_ n: Int) -> String {
    switch n {
    case ..<1000: return String(n)
    case ..<1_000_000: return String(format: "%.1fk", Double(n) / 1000)
    default: return String(format: "%.1fM", Double(n) / 1_000_000)
    }
  }
  public static func cost(_ micros: Int) -> String {
    let dollars = Double(micros) / 1_000_000
    return String(format: dollars >= 0.01 ? "$%.2f" : "$%.3f", dollars)
  }
  /// "输入 12.4k（缓存 9.1k）· 输出 1.2k · $0.04"; parts the agent did not report are left out.
  public var summary: String {
    var parts = [String]()
    if let input {
      let cache = (cached ?? 0) > 0 ? "（缓存 \(Self.count(cached!))）" : ""
      parts.append("输入 \(Self.count(input))\(cache)")
    }
    if let output {
      let thinking = (reasoning ?? 0) > 0 ? "（推理 \(Self.count(reasoning!))）" : ""
      parts.append("输出 \(Self.count(output))\(thinking)")
    }
    if let costMicros, costMicros > 0 { parts.append(Self.cost(costMicros)) }
    return parts.joined(separator: " · ")
  }
}

extension TurnMetrics {
  public static func duration(_ seconds: Double) -> String {
    let s = Int(seconds.rounded())
    if s < 1 { return "不到 1 秒" }
    return s < 60 ? "\(s) 秒" : String(format: "%d 分 %02d 秒", s / 60, s % 60)
  }
  /// One line for a finished turn: duration first, then usage.
  public var summary: String {
    ([duration.map(Self.duration)] + [usage.summary])
      .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
  }
}
