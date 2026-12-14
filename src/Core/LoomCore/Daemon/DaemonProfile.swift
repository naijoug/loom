import CryptoKit
import Darwin
import Foundation
import LoomSystem

// Where a loomd profile lives on disk (Application Support or LOOM_DATA_DIR), its private
// socket path, and opening the profile's Store.

struct DaemonProfile {
  let legacy: URL
  let root: URL
  let socket: String
  init(base: URL? = nil) throws {
    let fm = FileManager.default
    let original =
      base ?? ProcessInfo.processInfo.environment["LOOM_DATA_DIR"].map(URL.init(fileURLWithPath:))
      ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(
        "Loom Native")
    // Resolve existing parent symlinks even before the profile is created.
    // Otherwise first and subsequent clients can derive different socket names.
    var parent = original.standardizedFileURL
    var missing = [String]()
    while parent.path != "/", !fm.fileExists(atPath: parent.path) {
      missing.append(parent.lastPathComponent)
      parent.deleteLastPathComponent()
    }
    legacy = missing.reversed().reduce(parent.resolvingSymlinksInPath()) {
      $0.appendingPathComponent($1, isDirectory: true)
    }
    root = legacy.appendingPathComponent("runtime-v2", isDirectory: true)
    let directory = URL(fileURLWithPath: "/tmp/loom-\(geteuid())")
    try Self.privateDirectory(directory)
    let digest = SHA256.hash(data: Data(root.path.utf8)).prefix(16).map {
      String(format: "%02x", $0)
    }.joined()
    socket = directory.appendingPathComponent(digest + ".sock").path
  }

  static func privateDirectory(_ url: URL) throws {
    // Concurrent cold starts can inspect the leaf before FileManager has applied
    // its attributes. Give it the final mode at creation, never chmod an existing path.
    let parent = url.deletingLastPathComponent()
    if !FileManager.default.fileExists(atPath: parent.path) {
      try FileManager.default.createDirectory(
        at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    guard mkdir(url.path, 0o700) == 0 || errno == EEXIST else {
      throw LoomError("Cannot create runtime directory: \(url.path)")
    }
    var info = stat()
    guard lstat(url.path, &info) == 0, info.st_uid == geteuid(),
      info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0
    else {
      throw LoomError(
        "Runtime directory must be private and owned by the current user: " + url.path)
    }
  }

  // Called only after acquiring the profile's instance lock. A crashed first import
  // leaves the old database intact. Only a fully verified backup becomes visible.
  func openStore() throws -> Store {
    let fm = FileManager.default
    let target = root.appendingPathComponent("runtime.sqlite")
    let original = legacy.appendingPathComponent("loom.sqlite")
    if !fm.fileExists(atPath: target.path), fm.fileExists(atPath: original.path) {
      let staging = root.appendingPathComponent("import-" + UUID().uuidString)
      defer { try? fm.removeItem(at: staging) }
      try Self.copyDatabase(
        from: original, to: staging, lockDirectory: legacy.appendingPathComponent("locks"))
      try fm.moveItem(at: staging, to: target)
    }
    let store = try Store(root: root, databaseName: "runtime.sqlite")
    for row in try store.rows("SELECT DISTINCT conversation FROM turns WHERE status='running'") {
      if let id = row[0] { try store.recover(id) }
    }
    return store
  }

  private static func copyDatabase(from original: URL, to staging: URL, lockDirectory: URL) throws {
    var src: OpaquePointer?
    var dst: OpaquePointer?
    var reservation: OpaquePointer?
    defer {
      sqlite3_close(src)
      sqlite3_close(dst)
      sqlite3_close(reservation)
    }
    guard sqlite3_open_v2(original.path, &src, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
      sqlite3_open(staging.path, &dst) == SQLITE_OK
    else { throw LoomError("Cannot open profile backup") }
    func query(_ db: OpaquePointer?, _ sql: String) throws -> [String] {
      var stmt: OpaquePointer?
      guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
        throw LoomError("Invalid profile database")
      }
      defer { sqlite3_finalize(stmt) }
      var values = [String]()
      while true {
        switch sqlite3_step(stmt) {
        case SQLITE_ROW: values.append(String(cString: sqlite3_column_text(stmt, 0)))
        case SQLITE_DONE: return values
        default: throw LoomError("Could not read profile snapshot")
        }
      }
    }
    // Hold a write reservation on a separate connection while the read-only
    // backup captures WAL. Probe each run lease independently, so even large
    // profiles need only a constant number of open file descriptors.
    guard sqlite3_open_v2(original.path, &reservation, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
      sqlite3_exec(reservation, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK
    else {
      throw LoomError("Close the previous Loom clients before importing this profile.")
    }
    _ = try query(src, "BEGIN")
    for id in try query(src, "SELECT id FROM conversations") {
      guard UUID(uuidString: id) != nil else { throw LoomError("Invalid legacy conversation") }
      let file = lockDirectory.appendingPathComponent(id)
      if FileManager.default.fileExists(atPath: file.path) {
        do { _ = try Lease(file) } catch {
          throw LoomError("Close the previous Loom app and wait for active runs before importing.")
        }
      }
    }
    guard let backup = sqlite3_backup_init(dst, "main", src, "main") else {
      throw LoomError("Cannot start online backup")
    }
    let result = sqlite3_backup_step(backup, -1)
    guard sqlite3_backup_finish(backup) == SQLITE_OK, result == SQLITE_DONE,
      try query(dst, "PRAGMA integrity_check") == ["ok"],
      try query(dst, "PRAGMA foreign_key_check").isEmpty
    else { throw LoomError("Profile backup verification failed") }
    for table in [
      "projects", "conversations", "turns", "events", "citations", "research_requests",
      "local_agents", "approvals",
    ] {
      if try query(src, "SELECT name FROM sqlite_master WHERE name='\(table)'").isEmpty {
        continue
      }
      let sql = "SELECT COUNT(*) FROM \(table)"
      guard try query(src, sql) == query(dst, sql) else {
        throw LoomError("Profile table verification failed: " + table)
      }
    }
    _ = try query(dst, "PRAGMA journal_mode=DELETE")
  }
}
