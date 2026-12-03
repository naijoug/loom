import Foundation

public struct SequencedEvent: Codable {
  public let seq: Int
  public let event: RunEvent
}
struct EventPage: Codable {
  let events: [SequencedEvent]
  let terminal: Bool
  let snapshot: Turn?
}
extension Store {
  func installRuntimeJournal() throws {
    try transaction {
      let version = try rows("PRAGMA user_version").first?[0]
      guard version == "0" || version == "2" else {
        throw LoomError("Unsupported runtime profile version")
      }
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

  func eventPage(_ run: String, after: Int) throws -> EventPage {
    try transaction {
      guard let row = try rows("SELECT conversation,status FROM turns WHERE id=?", [run]).first,
        let id = row[0], after >= 0
      else { throw LoomError("Unknown run or invalid cursor") }
      let events = try rows(
        "SELECT seq,type,value FROM journal WHERE run=? AND seq>? ORDER BY seq LIMIT 64",
        [run, String(after)]
      ).map {
        SequencedEvent(seq: Int($0[0]!)!, event: RunEvent($0[1]!, run, $0[2]!))
      }
      let high =
        Int(try rows("SELECT MAX(seq) FROM journal WHERE run=?", [run]).first?[0] ?? "0") ?? 0
      guard after <= high else { throw LoomError("Cursor exceeds committed history") }
      let snapshot =
        events.first?.event.type == "snapshot" ? try history(id).first { $0.id == run } : nil
      return EventPage(
        events: events, terminal: row[1] != "running" && (events.last?.seq ?? after) == high,
        snapshot: snapshot)
    }
  }
}
