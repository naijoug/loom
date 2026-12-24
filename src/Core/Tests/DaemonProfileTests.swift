import Foundation
import ServiceManagement
import XCTest

@testable import LoomCore

final class DaemonProfileTests: XCTestCase {
  func testConcurrentPrivateDirectoryCreationAndUnsafeExistingPaths() throws {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: base) }
    let root = base.appendingPathComponent("data/runtime-v2")
    DispatchQueue.concurrentPerform(iterations: 16) { _ in
      do { try DaemonProfile.privateDirectory(root) }
      catch { XCTFail("Concurrent directory creation failed: \(error)") }
    }
    let link = base.appendingPathComponent("link")
    try fm.createSymbolicLink(at: link, withDestinationURL: root)
    XCTAssertThrowsError(try DaemonProfile.privateDirectory(link))
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
    XCTAssertThrowsError(try DaemonProfile.privateDirectory(root))
    XCTAssertEqual(try fm.attributesOfItem(atPath: root.path)[.posixPermissions] as? Int, 0o755)
  }

  func testActiveLegacyLeasePreventsCutover() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let old = try Store(root: base)
    let c = try old.create(.research, project: nil, agent: .claude)
    let profile = try DaemonProfile(base: base)
    try DaemonProfile.privateDirectory(profile.root)
    let lease = try old.lease(c)
    try withExtendedLifetime(lease) {
      XCTAssertThrowsError(try profile.openStore())
      XCTAssertFalse(
        FileManager.default.fileExists(
          atPath: profile.root.appendingPathComponent("runtime.sqlite").path))
    }
  }

  func testImportedHistorySnapshotAndRollback() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let old = try Store(root: base)
    try old.rows("PRAGMA wal_autocheckpoint=0")
    let p = try old.register(base.path)
    let c = try old.researchForRequest(
      "creation", question: "Q", project: p.id, agent: .claude, model: nil)
    try old.rows("INSERT INTO turns VALUES('t',?,'creation','Q','answer','completed','')", [c.id])
    try old.rows("INSERT INTO citations VALUES('t','Config.swift','1','1',NULL)")
    let profile = try DaemonProfile(base: base)
    try DaemonProfile.privateDirectory(profile.root)
    let new = try profile.openStore()
    XCTAssertEqual(
      try new.researchForRequest(
        "creation", question: "Q", project: p.id, agent: .claude, model: nil
      ).id, c.id)
    let page = try new.eventPage("t", after: 0)
    XCTAssertEqual(page.events.map(\.seq), [1])
    XCTAssertEqual(page.snapshot?.answer, "answer")
    XCTAssertTrue(page.terminal)
    XCTAssertEqual(try new.citations("t").first?.path, "Config.swift")
    _ = try new.create(.chat, project: p.id, agent: .codex)
    XCTAssertTrue(try old.conversations(.chat).isEmpty)
    let rollback = try Store(root: base)
    XCTAssertEqual(try rollback.history(c.id).first?.answer, "answer")
    _ = try rollback.create(.research, project: nil, agent: .claude)
    XCTAssertEqual(try new.conversations(.research).count, 1)
    XCTAssertEqual(try profile.openStore().conversations(.chat).count, 1)
  }

  func testMissingProfileUnderSymlinkKeepsSocketAcrossFirstLaunch() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let target = dir.appendingPathComponent("real")
    let link = dir.appendingPathComponent("alias")
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
    let nested = link.appendingPathComponent("new/data")
    let before = try DaemonProfile(base: nested)
    try DaemonProfile.privateDirectory(before.root)
    XCTAssertEqual(before.socket, try DaemonProfile(base: nested).socket)
    XCTAssertEqual(
      before.socket, try DaemonProfile(base: target.appendingPathComponent("new/data")).socket)
  }

  func testInstalledServiceApprovalAndRegistration() throws {
    var state = SMAppService.Status.notRegistered
    func enable(_ register: @escaping () throws -> Void) -> Bool {
      BackgroundService(status: { state }, register: register).enable()
    }
    XCTAssertTrue(enable { state = .enabled })
    // Not allowed in Login Items: the client starts the bundled helper instead of failing.
    state = .requiresApproval
    XCTAssertFalse(enable { XCTFail("Unexpected registration") })
    state = .notRegistered
    XCTAssertFalse(enable { state = .requiresApproval })
    // Without a registrable signature too.
    state = .notFound
    XCTAssertFalse(enable {})
    // A newly installed app is `.notFound` until it registers for the first time.
    XCTAssertTrue(enable { state = .enabled })
    state = .notRegistered
    struct Refused: Error {}
    XCTAssertFalse(enable { throw Refused() })
  }

  /// macOS blocks the login item: the client starts loomd itself. After the user allows it,
  /// launchd's loomd waits for that one and then takes over.
  func testBlockedLoginItemStartsHelperAndLaunchdTakesOverLater() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let loomd = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
      .appendingPathComponent("loomd")
    var state = SMAppService.Status.notFound
    let client = try DaemonClient(
      base: base,
      service: BackgroundService(status: { state }, register: { state = .requiresApproval }),
      helper: loomd)
    let first = try XCTUnwrap(client.info()["pid"].flatMap(Int32.init))
    defer { kill(first, SIGTERM) }

    func launch(_ environment: [String: String]) throws -> Process {
      let p = Process()
      p.executableURL = loomd
      p.arguments = ["--profile", base.path]
      p.environment = ["PATH": "/usr/bin:/bin", "HOME": base.path, "LOOM_DATA_DIR": base.path]
        .merging(environment) { $1 }
      p.standardError = FileHandle.nullDevice
      try p.run()
      return p
    }
    let other = try launch([:])
    let launchd = try launch(["XPC_SERVICE_NAME": BackgroundService.label])
    defer { if launchd.isRunning { launchd.terminate() } }
    let deadline = Date(timeIntervalSinceNow: 5)
    while other.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    XCTAssertFalse(other.isRunning, "a second loomd started by hand still exits")
    XCTAssertTrue(launchd.isRunning, "launchd's loomd waits instead of being restarted repeatedly")
    XCTAssertEqual(try client.info()["pid"], String(first))

    state = .enabled
    _ = try client.restartWhenIdle()
    var pid = String(first)
    let handover = Date(timeIntervalSinceNow: 8)
    while pid == String(first), Date() < handover {
      Thread.sleep(forTimeInterval: 0.1)
      pid = (try? client.info()["pid"]) ?? pid
    }
    XCTAssertEqual(pid, String(launchd.processIdentifier))
  }
}
