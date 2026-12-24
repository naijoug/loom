import CryptoKit
import Darwin
import Foundation
import LoomSystem

/// loomd's socket server: the hello/capabilities handshake per connection, and `runDaemon`,
/// which takes the profile lease, owns the private Unix socket and accepts clients.

extension DaemonHost {
  func handle(_ socket: LocalSocket) {
    var id: Any = NSNull()
    do {
      for stage in 0...1 {
        let msg = try socket.receive()
        id = msg["id"] ?? NSNull()
        guard msg["jsonrpc"] as? String == "2.0", id is String || id is NSNumber,
          let method = msg["method"] as? String, let p = msg["params"] as? Fields
        else { throw LoomError("Invalid JSON-RPC request") }
        let result: Any
        if stage == 0 {
          guard method == "hello", p["major"] == "1", let offered = Int(p["frameLimit"] ?? ""),
            offered >= 1024
          else {
            throw LoomError("Incompatible Loom protocol. Update the client and loomd.")
          }
          socket.limit = min(offered, wireLimit)
          result = [
            "major": "1", "profile": db.root.path, "frameLimit": String(socket.limit),
            "capabilities":
              "subscribe,approve,stop,terminal,acp,attention,chatRetry,chatModel,chatTimeline,chatQueue,approveSession,checkpoint,restartWhenIdle,providers,agentResources,steer,bot,conversationManage,revert,projectChanges,projectChecks,worktrees,library,tasks",
          ].merging(LoomVersion.current.fields) { a, _ in a }
        } else {
          let env = try msg["environment"].map { try wireDecode(LaunchEnvironment.self, $0) }
          result = try dispatch(method, p, env: env)
        }
        try socket.send(["jsonrpc": "2.0", "id": id, "result": result])
      }
    } catch is Restarting {
      return  // closing without a reply makes the client retry against the new loomd
    } catch {
      try? socket.send([
        "jsonrpc": "2.0", "id": id,
        "error": ["code": -32000, "message": error.localizedDescription],
      ])
    }
  }
}

let profileBusyMessage = "Profile already has an owner"

public func runDaemon(base: URL? = nil, onCommittedEvent: @escaping (RunEvent) -> Void = { _ in })
  throws
{
  let profile = try DaemonProfile(base: base)
  try DaemonProfile.privateDirectory(profile.root)
  // launchd restarts a loomd that exits, so the one it started waits for a loomd that a client
  // started directly (before the user allowed the login item) and takes over when that exits.
  let startedByLaunchd =
    ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == BackgroundService.label
  let lease = try Lease(
    profile.root.appendingPathComponent("instance.lock"), busy: profileBusyMessage,
    wait: startedByLaunchd)
  try withExtendedLifetime(lease) {
    var stale = stat()
    if lstat(profile.socket, &stale) == 0 {
      guard stale.st_mode & S_IFMT == S_IFSOCK, stale.st_uid == geteuid() else {
        throw LoomError("A different file occupies the runtime socket path.")
      }
      let existing = loom_socket_connect(profile.socket)
      if existing >= 0 {
        close(existing)
        throw LoomError("Profile already has a listener")
      }
      guard errno == ECONNREFUSED || errno == ENOENT else {
        throw LoomError("Cannot verify stale socket")
      }
      unlink(profile.socket)
    }
    let host = try DaemonHost(
      profile.openStore(), socketPath: profile.socket, onCommit: onCommittedEvent)
    let fd = loom_socket_listen(profile.socket)
    guard fd >= 0 else { throw LoomError("Cannot listen on private runtime socket") }
    var original = stat()
    guard lstat(profile.socket, &original) == 0 else {
      close(fd)
      throw LoomError("Runtime socket disappeared")
    }
    defer {
      close(fd)
      var current = stat()
      if lstat(profile.socket, &current) == 0 && current.st_ino == original.st_ino {
        unlink(profile.socket)
      }
    }
    while FileManager.default.fileExists(atPath: profile.root.path), !host.readyToExit() {
      var check = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
      guard poll(&check, 1, 1000) > 0 else { continue }
      let peer = loom_socket_accept(fd)
      if peer >= 0 {
        DispatchQueue.global(qos: .userInitiated).async { host.handle(LocalSocket(peer)) }
      }
    }
  }
}
