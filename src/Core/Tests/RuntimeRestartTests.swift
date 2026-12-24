import Foundation
import XCTest
@testable import LoomCore

/// Version bookkeeping, the bundled CLI link and "restart when idle" for loomd.
final class RuntimeRestartTests: XCTestCase {
  private var root: URL!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root)
  }

  func testVersionFilesAgree() throws {
    let repo = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
    let version = try String(contentsOf: repo.appendingPathComponent("VERSION"), encoding: .utf8)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    XCTAssertEqual(version, LoomVersion.current.marketing)
    let project = try String(
      contentsOf: repo.appendingPathComponent("src/macOS/project.yml"), encoding: .utf8)
    XCTAssertTrue(project.contains("MARKETING_VERSION: \"\(LoomVersion.current.marketing)\""))
    XCTAssertTrue(project.contains("CURRENT_PROJECT_VERSION: \"\(LoomVersion.current.build)\""))
    XCTAssertNotNil(
      String(LoomVersion.current.build).range(
        of: #"^\d{2}(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])([01]\d|2[0-3])[0-5]\d$"#,
        options: .regularExpression), "build is YYMMDDHHmm")
  }

  func testVersionOrderingAndParsing() {
    let v = { LoomVersion(marketing: $0, build: $1) }
    XCTAssertLessThan(v("0.1.0", 9), v("0.2.0", 1))
    XCTAssertLessThan(v("0.9.0", 1), v("0.10.0", 1))
    XCTAssertLessThan(v("1.0", 1), v("1.0.1", 1))
    XCTAssertLessThan(v("1.0.0", 1), v("1.0.0", 2))
    XCTAssertLessThan(v("0.1.3", 4), v("0.1.3", 2_612_232_040))
    XCTAssertEqual(v("1.0", 3), v("1.0.0", 3))
    XCTAssertEqual(v("1.0.0-rc1", 3), v("1.0.0", 3))
    XCTAssertEqual(LoomVersion(fields: ["version": "0.3.0", "build": "7"]), v("0.3.0", 7))
    XCTAssertNil(LoomVersion(fields: ["pid": "1"]))
    XCTAssertNil(LoomVersion(fields: ["version": "0.3.0", "build": "x"]))
  }

  func testCommandLineInstallerLinksOnlyItsOwnTool() throws {
    let fm = FileManager.default
    let app = root.appendingPathComponent("Loom.app")
    let helpers = app.appendingPathComponent("Contents/Helpers")
    try fm.createDirectory(at: helpers, withIntermediateDirectories: true)
    let home = root.appendingPathComponent("home")
    let installer = CommandLineInstaller.bundled(in: app, home: home)
    XCTAssertEqual(installer.state, .unavailable)
    XCTAssertThrowsError(try installer.install())

    try "#!/bin/sh\n".write(to: installer.tool, atomically: true, encoding: .utf8)
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installer.tool.path)
    XCTAssertEqual(installer.state, .notInstalled)
    try installer.install()
    XCTAssertEqual(installer.state, .installed)
    XCTAssertEqual(
      try fm.destinationOfSymbolicLink(atPath: installer.link.path), installer.tool.path)
    XCTAssertTrue(installer.linkDirectoryIsOnPath("/usr/bin:\(home.path)/.local/bin/"))
    XCTAssertFalse(installer.linkDirectoryIsOnPath("/usr/bin:/bin"))

    // A link to another program is replaced only when asked.
    try fm.removeItem(at: installer.link)
    try fm.createSymbolicLink(atPath: installer.link.path, withDestinationPath: "/usr/bin/true")
    XCTAssertEqual(installer.state, .linkedElsewhere("/usr/bin/true"))
    XCTAssertThrowsError(try installer.install())
    try installer.uninstall()  // not ours: left in place
    XCTAssertEqual(installer.state, .linkedElsewhere("/usr/bin/true"))
    try installer.install(replacing: true)
    XCTAssertEqual(installer.state, .installed)
    try installer.uninstall()
    XCTAssertEqual(installer.state, .notInstalled)

    // A regular file is never touched.
    try "mine".write(to: installer.link, atomically: true, encoding: .utf8)
    XCTAssertEqual(installer.state, .occupied)
    XCTAssertThrowsError(try installer.install(replacing: true))
    XCTAssertEqual(try String(contentsOf: installer.link, encoding: .utf8), "mine")
  }

  func testOlderLoomdExitsOnlyOnceIdle() throws {
    let base = root.appendingPathComponent("daemon")
    let project = root.appendingPathComponent("project")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    let fakeClaude = root.appendingPathComponent("fake-claude")
    try """
      #!/usr/bin/python3
      import json, sys, time
      def out(**frame):
          print(json.dumps(frame), flush=True)
      for line in sys.stdin:
          msg = json.loads(line)
          if msg.get("type") == "control_request":
              out(type="control_response", response={"subtype": "success", "request_id": msg["request_id"]})
              continue
          prompt = msg["message"]["content"]
          if "SLOW" in prompt:
              time.sleep(1.5)
          reply = "done:" + prompt.splitlines()[-1]
          out(type="result", subtype="success", result=reply, session_id="s1")
      """.write(to: fakeClaude, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700], ofItemAtPath: fakeClaude.path)

    let loomd = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
      .appendingPathComponent("loomd")
    func launch() throws -> Process {
      let p = Process()
      p.executableURL = loomd
      p.arguments = ["--profile", base.path]
      p.environment = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": root.path, "LOOM_DATA_DIR": base.path,
      ]
      p.standardInput = FileHandle.nullDevice
      p.standardOutput = FileHandle.nullDevice
      p.standardError = FileHandle.nullDevice
      try p.run()
      return p
    }
    func waitForExit(_ p: Process, seconds: Double) -> Bool {
      let deadline = Date(timeIntervalSinceNow: seconds)
      while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
      return !p.isRunning
    }
    let client = try DaemonClient(base: base)
    func ready() -> Bool {
      let deadline = Date(timeIntervalSinceNow: 5)
      while Date() < deadline {
        if (try? client.revisionWithCapabilities().capabilities.contains("restartWhenIdle")) == true {
          return true
        }
        Thread.sleep(forTimeInterval: 0.05)
      }
      return false
    }

    var daemon = try launch()
    defer { if daemon.isRunning { daemon.terminate() } }
    XCTAssertTrue(ready())
    XCTAssertEqual(try client.runtimeVersion(), LoomVersion.current)

    try client.saveAgent(.claude, enabled: true, path: fakeClaude.path, model: nil)
    let chat = try client.create(.chat, project: client.register(project.path).id, agent: .claude)
    _ = try client.start(chat.id, question: "SLOW one", access: .ask, interactive: true)
    _ = try client.enqueueTurn(
      chat.id, question: "SLOW two", request: "restart-q1", access: .ask, interactive: true)

    let waiting = try client.restartWhenIdle()
    XCTAssertEqual(waiting["turns"], 1)
    XCTAssertEqual(waiting["queued"], 1)
    XCTAssertFalse(waitForExit(daemon, seconds: 1.2), "loomd must wait for the running turn")
    // The queued turn still runs; loomd exits after both finish.
    XCTAssertTrue(waitForExit(daemon, seconds: 8), "loomd should exit once idle")
    XCTAssertEqual(daemon.terminationStatus, 0)

    daemon = try launch()
    XCTAssertTrue(ready())
    let turns = try client.history(chat.id)
    XCTAssertEqual(turns.map(\.question), ["SLOW one", "SLOW two"])
    XCTAssertEqual(turns.map(\.status), ["completed", "completed"])

    // Already idle: exits within the accept loop's one-second poll.
    let idle = try client.restartWhenIdle()
    XCTAssertEqual(idle.values.reduce(0, +), 0)
    XCTAssertTrue(waitForExit(daemon, seconds: 3))
  }
}
