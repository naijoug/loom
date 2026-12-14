import Foundation

// Per-run event journal: sequenced runtime events and tool records stored in SQLite, paged
// for followers (`run.watch`, live timelines).

public struct SequencedEvent: Codable {
  public let seq: Int
  public let event: RunEvent
  public var tool: ToolEvent? = nil
}
struct EventPage: Codable {
  let events: [SequencedEvent]
  let terminal: Bool
  let snapshot: Turn?
  var metrics: TurnMetrics? = nil
}
extension Store {
  func installRuntimeJournal() throws {
    try transaction {
      let version = try rows("PRAGMA user_version").first?[0]
      guard version == "0" || version == "2" else {
        throw LoomError("Unsupported runtime profile version")
      }
      try rows(
        """
        CREATE TABLE IF NOT EXISTS turn_event_details(
          run TEXT NOT NULL, seq INTEGER NOT NULL, version INTEGER NOT NULL, payload TEXT NOT NULL,
          PRIMARY KEY(run,seq), FOREIGN KEY(run,seq) REFERENCES journal(run,seq)) WITHOUT ROWID
        """)
      if version == "2" { return }
      try rows(
        """
        CREATE TABLE journal(run TEXT NOT NULL REFERENCES turns(id), seq INTEGER NOT NULL,
        type TEXT NOT NULL,value TEXT NOT NULL, PRIMARY KEY(run,seq)) WITHOUT ROWID
        """)
      try rows("CREATE UNIQUE INDEX terminal_once ON journal(run) WHERE type='finished'")
      try rows(
        "CREATE TABLE receipts(method TEXT NOT NULL,request TEXT NOT NULL,signature TEXT NOT NULL,result TEXT NOT NULL,PRIMARY KEY(method,request))"
      )
      try rows("INSERT INTO journal SELECT id,1,'snapshot','' FROM turns")
      try rows(
        """
        CREATE TRIGGER journal_event AFTER INSERT ON events BEGIN
        INSERT INTO journal VALUES(NEW.turn,(SELECT COALESCE(MAX(seq),0)+1 FROM journal WHERE run=NEW.turn),NEW.type,NEW.value);
        END
        """)
      try rows(
        """
        CREATE TRIGGER journal_recovery AFTER UPDATE OF status ON turns
        WHEN OLD.status='running' AND NEW.status='interrupted' AND
        NOT EXISTS(SELECT 1 FROM journal WHERE run=NEW.id AND type='finished') BEGIN
        INSERT INTO events VALUES(NEW.id,'finished','interrupted'); END
        """)
      try rows("PRAGMA user_version=2")
    }
  }

  func recordTool(_ run: String, type: String, label: String, tool: ToolEvent) throws {
    try transaction {
      try rows("INSERT INTO events VALUES(?,?,?)", [run, type, label])
      guard recordsRunJournal else { return }
      let payload = String(decoding: try JSONEncoder().encode(tool), as: UTF8.self)
      try rows(
        "INSERT INTO turn_event_details SELECT ?,MAX(seq),1,? FROM journal WHERE run=?",
        [run, payload, run])
    }
  }

  func journalEntries(_ run: String, after: Int, details: Bool, limit: Int) throws -> [SequencedEvent] {
    let select = details ? "CASE WHEN d.version=1 THEN d.payload END" : "NULL"
    let join = details ? "LEFT JOIN turn_event_details d ON d.run=j.run AND d.seq=j.seq" : ""
    return try rows(
      """
      SELECT j.seq,j.type,j.value,\(select) FROM journal j \(join)
      WHERE j.run=? AND j.seq>? ORDER BY j.seq LIMIT ?
      """, [run, String(after), String(limit)]
    ).map { row in
      let tool = row[3].flatMap { try? JSONDecoder().decode(ToolEvent.self, from: Data($0.utf8)) }
      return SequencedEvent(seq: Int(row[0]!)!, event: RunEvent(row[1]!, run, row[2]!), tool: tool)
    }
  }

  func eventPage(_ run: String, after: Int, details: Bool = false) throws -> EventPage {
    try transaction {
      guard let row = try rows("SELECT conversation,status FROM turns WHERE id=?", [run]).first,
        let id = row[0], after >= 0
      else { throw LoomError("Unknown run or invalid cursor") }
      let events = try journalEntries(run, after: after, details: details, limit: 64)
      let high =
        Int(try rows("SELECT MAX(seq) FROM journal WHERE run=?", [run]).first?[0] ?? "0") ?? 0
      guard after <= high else { throw LoomError("Cursor exceeds committed history") }
      let snapshot =
        !details && events.first?.event.type == "snapshot"
        ? try turnSlice(id, offset: 0, limit: 1, run: run).first : nil
      return EventPage(
        events: events, terminal: row[1] != "running" && (events.last?.seq ?? after) == high,
        snapshot: snapshot, metrics: details ? try metrics(run).0 : nil)
    }
  }
}
