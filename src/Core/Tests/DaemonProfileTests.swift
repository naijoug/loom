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
    XCTAssertTrue(try DaemonClient.enableService(status: { state }, register: { state = .enabled }))
    XCTAssertThrowsError(
      try DaemonClient.enableService(
        status: { .requiresApproval }, register: { XCTFail("Unexpected registration") }))
    state = .notRegistered
    XCTAssertThrowsError(
      try DaemonClient.enableService(status: { state }, register: { state = .requiresApproval }))
    // Without a registrable signature the app falls back to starting the bundled helper.
    XCTAssertFalse(try DaemonClient.enableService(status: { .notFound }, register: {}))
    // A newly installed app is `.notFound` until it registers for the first time.
    state = .notFound
    XCTAssertTrue(try DaemonClient.enableService(status: { state }, register: { state = .enabled }))
    state = .notRegistered
    struct Refused: Error {}
    XCTAssertFalse(try DaemonClient.enableService(status: { state }, register: { throw Refused() }))
  }
}
