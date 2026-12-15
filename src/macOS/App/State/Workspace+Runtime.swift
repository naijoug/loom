import Darwin
import Foundation
import LoomCore

// loomd version and the switch to the bundled loomd after an App update. The App asks an
// older loomd to exit once idle; launchd (or the next connection) then starts the loomd
// inside the new bundle. Polling reconnects on its own, which calls checkRuntime again.

extension Workspace {
  /// Reads loomd's version on every (re)connection and, when it is older than this App,
  /// asks it to restart once idle.
  func checkRuntime(restartable: Bool) {
    guard let db else { return }
    Task {
      let info = try? await Task.detached { try db.info() }.value
      runtimeInfoLoaded = info != nil
      runtimeVersion = info.flatMap(LoomVersion.init(fields:))
      runtimePID = info?["pid"].flatMap(Int32.init)
      guard restartable, let version = runtimeVersion, version < LoomVersion.current else {
        runtimeUpgrade = nil
        return
      }
      runtimeUpgrade = try? await Task.detached { try db.restartWhenIdle() }.value
    }
  }

  /// Switches now, closing the old loomd's terminals; turns and approvals still finish first.
  func restartRuntimeNow() {
    guard let db else { return }
    Task {
      do {
        runtimeUpgrade = try await Task.detached { try db.restartWhenIdle(closeTerminals: true) }
          .value
      } catch { self.error = error.localizedDescription }
    }
  }

  /// A loomd from before version reporting cannot restart itself. Stop it only when no
  /// turn, approval or terminal depends on it; the next connection starts the bundled one.
  func restartLegacyRuntime() {
    guard let db, let pid = runtimePID else { return }
    Task {
      do {
        let (statuses, terminals) = try await Task.detached {
          (try db.statuses(), try db.terminals())
        }.value
        let busy =
          statuses.contains { $0.attention == .running || $0.attention == .approval }
          || terminals.contains { $0.exitCode == nil }
        guard !busy else {
          self.error = "有正在运行的回合、待审批项或终端。结束后再重启后台服务。"
          return
        }
        kill(pid, SIGTERM)
      } catch { self.error = error.localizedDescription }
    }
  }
}
