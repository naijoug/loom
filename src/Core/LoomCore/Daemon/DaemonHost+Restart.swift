import Foundation

/// "Restart when idle": after an App update the running loomd is older than the bundled one.
/// A client asks it to exit as soon as nothing depends on it; launchd (or the next client)
/// then starts the bundled loomd. Nothing is refused meanwhile: work that arrives before
/// loomd is idle simply postpones the exit.

/// Thrown once loomd has decided to exit. The socket closes without a reply, so the client
/// sees a lost connection and retries against the new loomd (mutations carry receipts).
struct Restarting: Error {}

struct RestartState {
  var requested = false
  var closeTerminals = false
  /// Set under `commands` once loomd is idle; from then on mutations are dropped.
  var closing = false
}

extension DaemonHost {
  /// Work that keeps loomd running: turns, queued turns, project checks, pending approvals and
  /// terminals whose process is still alive. Call with `commands` held.
  func busyCounts() throws -> [String: Int] {
    let queued = try db.rows(
      "SELECT COUNT(*) FROM queued_turns WHERE state IN ('queued','dispatching')"
    ).first?[0].flatMap(Int.init) ?? 0
    return [
      "turns": runs.count, "queued": queued, "approvals": broker.pending.count,
      "terminals": terminals.liveCount(), "checks": checks.count + commits,
    ]
  }

  func requestRestart(_ p: Fields) throws -> Fields {
    try commands.withLock {
      restart.requested = true
      if p["terminals"] == "close" { restart.closeTerminals = true }
      var result = try busyCounts().mapValues(String.init)
      result["closeTerminals"] = restart.closeTerminals ? "1" : "0"
      return result
    }
  }

  /// Polled by the accept loop about once a second. True once loomd should stop listening.
  func readyToExit() -> Bool {
    commands.withLock {
      guard restart.requested, !restart.closing, let busy = try? busyCounts() else {
        return restart.closing
      }
      let blocking = busy["turns", default: 0] + busy["queued", default: 0]
        + busy["approvals", default: 0] + busy["checks", default: 0]
        + (restart.closeTerminals ? 0 : busy["terminals", default: 0])
      if blocking == 0 { restart.closing = true }
      return restart.closing
    }
  }

  /// For calls outside `commands`; mutations check `restart.closing` under the lock instead.
  var isClosing: Bool { commands.withLock { restart.closing } }
}
