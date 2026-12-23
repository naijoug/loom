import Foundation

/// Anchors refer to byte offsets in the one canonical answer. A tool finishes
/// where it first appeared, even when other tools completed out of order.
public struct TimelineMarker: Codable, Identifiable {
  public let id: Int
  public let offset: Int
  public var tool: ToolEvent?
  public var notice: String?
  var approval: String?
  /// The notice reports an approval; the views fold it into the tool it belongs to.
  public var isApproval: Bool { approval != nil }
}

public struct TurnSnapshot: Codable {
  private static let waitingApproval = "审批 · 等待审批"
  private static let expiredApproval = "审批未处理，已失效"

  public private(set) var turn: Turn
  public private(set) var highSeq = 0
  public private(set) var markers: [TimelineMarker] = []
  public private(set) var legacy = false

  init(_ turn: Turn) { self.turn = turn }
  public init(legacy turn: Turn) { self.turn = turn; legacy = true }

  public var tools: [ToolEvent] { markers.compactMap(\.tool) }

  public struct Block: Identifiable {
    public let id: Int
    public var text: String?
    public var marker: TimelineMarker?
  }

  public var blocks: [Block] {
    guard !legacy else { return [Block(id: 0, text: turn.answer)] }
    let bytes = turn.answer.utf8
    var cursor = bytes.startIndex
    var offset = 0
    var parts = [Block]()
    var textID = 0
    for marker in markers {
      guard marker.offset >= offset,
        let boundary = bytes.index(cursor, offsetBy: marker.offset - offset, limitedBy: bytes.endIndex)
      else { return [Block(id: 0, text: turn.answer)] }
      if boundary != cursor {
        parts.append(Block(id: textID, text: String(decoding: bytes[cursor..<boundary], as: UTF8.self)))
      }
      parts.append(Block(id: marker.id, marker: marker))
      textID = -marker.id
      offset = marker.offset
      cursor = boundary
    }
    if cursor != bytes.endIndex {
      parts.append(Block(id: textID, text: String(decoding: bytes[cursor...], as: UTF8.self)))
    }
    return parts
  }

  mutating func apply(_ events: [SequencedEvent], metrics: TurnMetrics? = nil) throws {
    if let metrics { turn.metrics = metrics }
    var positions = [Int: Int]()
    for (i, marker) in markers.enumerated() {
      if let tool = marker.tool { positions[tool.id] = i }
    }
    for item in events {
      let e = item.event
      guard e.runID == turn.id else { throw LoomError("Unexpected timeline run") }
      if item.seq <= highSeq { continue }
      guard item.seq == highSeq + 1 else { throw LoomError("Missing timeline event") }
      highSeq = item.seq
      switch e.type {
      case "snapshot":
        legacy = true
      case "textDelta":
        turn.answer += e.value
      case "toolStarted", "toolUpdated", "toolFinished":
        if e.type != "toolUpdated" { turn.tools.append(e.value) }
        guard let tool = item.tool else { legacy = true; continue }
        if let i = positions[tool.id] {
          markers[i].tool?.merge(tool)
        } else {
          positions[tool.id] = markers.count
          markers.append(TimelineMarker(id: item.seq, offset: turn.answer.utf8.count, tool: tool))
        }
      case "contextRebuilt", "plan":
        let text = e.type == "plan" ? "执行计划\n" + e.value : "上下文已重建 · " + e.value
        markers.append(TimelineMarker(id: item.seq, offset: turn.answer.utf8.count, notice: text))
      case "approval":
        let fields = e.value.components(separatedBy: " · ")
        guard fields.count >= 3, let key = fields.first else { continue }
        let decision = fields.last == "allow" || fields.last == "deny"
        let state = fields[fields.count - (decision ? 2 : 1)]
        let action = decision ? (fields.last == "allow" ? "允许" : "拒绝") : "审批"
        let index = markers.firstIndex(where: { $0.approval == key })
        let text: String
        switch state {
        case "requested": text = Self.waitingApproval
        case "decided": text = action + " · 已决定"
        case "delivered" where decision: text = "已" + action
        case "deliveryUnknown": text = action + " · 送达待确认"
        case "expired":
          // Recovery can expire a recorded decision before it reaches the agent.
          let previous = index.flatMap { markers[$0].notice }
          let answered = decision || previous?.hasSuffix(" · 已决定") == true
          text = answered ? "审批已失效，决定未送达" : Self.expiredApproval
        default: text = action + " · 状态未知"
        }
        if let i = index {
          markers[i].notice = text
        } else {
          markers.append(TimelineMarker(id: item.seq, offset: turn.answer.utf8.count,
            notice: text, approval: key))
        }
      default: break
      }
    }
  }

  init(turn: Turn, journal: [SequencedEvent]) throws {
    self.init(turn)
    // An incomplete old log must not make the canonical answer unreadable.
    if journal.enumerated().contains(where: { $0.element.seq != $0.offset + 1 }) {
      legacy = true
      highSeq = journal.last?.seq ?? 0
      return
    }
    self.turn.answer = ""
    self.turn.tools = []
    try apply(journal)
    if legacy || !self.turn.answer.utf8.elementsEqual(turn.answer.utf8) || self.turn.tools != turn.tools {
      legacy = true
      markers.removeAll()
    }
    self.turn = turn
    if turn.status != "running" {
      for i in markers.indices {
        if markers[i].tool?.state == .running { markers[i].tool?.state = .missing }
        if markers[i].approval != nil, markers[i].notice == Self.waitingApproval {
          markers[i].notice = Self.expiredApproval
        }
      }
    }
  }
}

public struct HistoryPage: Codable {
  public internal(set) var snapshots: [TurnSnapshot]
  public let older: String?
  /// Aggregated measurements before this page, without loading any earlier answers.
  public let earlier: TurnMetrics?
  var oversized: String?
}

extension Store {
  func snapshot(_ run: String) throws -> TurnSnapshot {
    try transaction {
      guard let id = try rows("SELECT conversation FROM turns WHERE id=?", [run]).first?[0],
        let turn = try turnSlice(id, offset: 0, limit: 1, run: run).first
      else { throw LoomError("Unknown turn") }
      return try TurnSnapshot(turn: turn, journal: journalEntries(run, after: 0, details: true, limit: -1))
    }
  }

  private func earlierMetrics(_ id: String, before: String) throws -> TurnMetrics? {
    let filter = """
      FROM turns t JOIN turn_metrics m ON t.id=m.turn
      WHERE t.conversation=? AND t.rowid < (SELECT rowid FROM turns WHERE id=?)
      """
    let r = try rows(
      """
      SELECT TOTAL(finished-started),SUM(input),SUM(cached),SUM(cacheWrite),SUM(output),
             SUM(reasoning),SUM(costMicros) \(filter) HAVING COUNT(*)>0
      """, [id, before]).first
    guard let r else { return nil }
    let c = try rows(
      """
      SELECT context,contextWindow \(filter) AND context IS NOT NULL AND contextWindow IS NOT NULL
      ORDER BY t.rowid DESC LIMIT 1
      """, [id, before]).first
    let n = r.map { $0.flatMap(Int.init) }
    return TurnMetrics(started: 0, finished: r[0].flatMap(Double.init),
      usage: TurnUsage(input: n[1], cached: n[2], cacheWrite: n[3], output: n[4], reasoning: n[5],
        context: c?[0].flatMap(Int.init), contextWindow: c?[1].flatMap(Int.init), costMicros: n[6]))
  }

  func recent(_ id: String, before: String?, limit: Int = 8) throws -> HistoryPage {
    try transaction {
      guard (1...32).contains(limit) else { throw LoomError("Invalid history limit") }
      _ = try conversation(id)
      var args = [id]
      var filter = "conversation=?"
      if let before {
        guard let row = try rows("SELECT rowid FROM turns WHERE conversation=? AND id=?",
          [id, before]).first?[0] else { throw LoomError("Invalid history boundary") }
        filter += " AND rowid<?"
        args.append(row)
      }
      let ids = try rows("SELECT id FROM turns WHERE \(filter) ORDER BY rowid DESC LIMIT ?",
        args + [String(limit + 1)]).compactMap { $0[0] }
      var page = [TurnSnapshot]()
      var size = 0
      var oversized: String?
      for run in ids.prefix(limit) {
        let item = try snapshot(run)
        size += try JSONEncoder().encode(item).count
        if size > wireLimit / 2 {
          if page.isEmpty { oversized = run }
          break
        }
        page.append(item)
      }
      let first = oversized ?? page.last?.turn.id
      let older = ids.count > (oversized == nil ? page.count : 1) ? first : nil
      return HistoryPage(snapshots: page.reversed(), older: older,
        earlier: try older.flatMap { try earlierMetrics(id, before: $0) }, oversized: oversized)
    }
  }
}
