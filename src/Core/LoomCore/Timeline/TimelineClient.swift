import Foundation
import CryptoKit

/// Usually one snapshot. Highly escaped payloads use bounded, verifiable chunks.
struct SnapshotResponse: Codable {
  var snapshot: TurnSnapshot?
  var chunk: Data?
  var hash: Data?
  var length: Int?

  init(_ value: TurnSnapshot, offset: Int) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let bytes = try encoder.encode(value)
    guard offset >= 0, offset < bytes.count else { throw LoomError("Invalid snapshot offset") }
    if bytes.count <= wireLimit / 2 && offset == 0 {
      snapshot = value
    } else {
      hash = Data(SHA256.hash(data: bytes))
      chunk = bytes.subdata(in: offset..<min(bytes.count, offset + wireLimit / 8))
      length = bytes.count
    }
  }
}

extension DaemonClient {
  public func recent(_ id: String, before: String? = nil) throws -> HistoryPage {
    var params = ["id": id]
    params["before"] = before
    var page: HistoryPage = try rpc("turn.recent", params, requiring: ["chatTimeline"])
    if let run = page.oversized { page.snapshots = [try snapshot(run)] }
    return page
  }

  public func snapshot(_ run: String) throws -> TurnSnapshot {
    var bytes = Data()
    var expected: Data?
    while true {
      let response: SnapshotResponse = try rpc("turn.snapshot",
        ["id": run, "offset": String(bytes.count)], requiring: ["chatTimeline"])
      if let value = response.snapshot, bytes.isEmpty, value.turn.id == run { return value }
      guard let part = response.chunk, !part.isEmpty, let size = response.length,
        let hash = response.hash, expected == nil || expected == hash,
        bytes.count + part.count <= size else { throw LoomError("Snapshot changed during transfer") }
      expected = hash
      bytes.append(part)
      if bytes.count == size {
        guard Data(SHA256.hash(data: bytes)) == hash else { throw LoomError("Invalid snapshot") }
        let value = try JSONDecoder().decode(TurnSnapshot.self, from: bytes)
        guard value.turn.id == run else { throw LoomError("Unexpected snapshot") }
        return value
      }
    }
  }

  /// One serial consumer owns the cursor. Publish a whole committed batch or a
  /// replacement snapshot, never a partially applied page.
  public func followTimeline(
    _ initial: TurnSnapshot, publish: (TurnSnapshot) async -> Void
  ) async throws {
    var current = initial
    let run = current.turn.id
    var gaps = 0
    while current.turn.status == "running" {
      try Task.checkCancellation()
      let page: EventPage = try rpc("run.subscribe",
        ["id": run, "afterSeq": String(current.highSeq), "details": "1"], requiring: ["chatTimeline"])
      try Task.checkCancellation()
      if page.terminal || page.events.contains(where: { $0.event.type == "snapshot" }) {
        current = try snapshot(run)
      } else if page.events.isEmpty && page.metrics == current.turn.metrics {
        continue
      } else {
        var next = current
        do {
          try next.apply(page.events, metrics: page.metrics)
          current = next
          gaps = 0
        } catch {
          gaps += 1
          if gaps <= 2 { continue }
          current = try snapshot(run)
          gaps = 0
        }
      }
      try Task.checkCancellation()
      await publish(current)
    }
  }
}
