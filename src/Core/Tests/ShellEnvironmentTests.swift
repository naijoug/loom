import Darwin
import Foundation
import XCTest

@testable import LoomCore

final class ShellEnvironmentTests: XCTestCase {
  private var root: URL!
  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }
  override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

  private func script(_ name: String, _ body: String) throws -> URL {
    let file = root.appendingPathComponent(name)
    try ("#!/bin/sh\n" + body + "\n").write(to: file, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
    return file
  }

  func testLoginOnlyExecutableAndBannerWithMultilineValues() throws {
    let bin = root.appendingPathComponent("cli dir")
    try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
    let stub = try script("stub", "exit 0")
    try FileManager.default.createSymbolicLink(
      at: bin.appendingPathComponent("claude"), withDestinationURL: stub)
    try
      "print 'startup banner'\nexport PATH=\"$HOME/cli dir:$PATH\"\nexport HTTPS_PROXY=$'one\\ntwo'\n"
      .write(to: root.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
    var seed = LaunchEnvironment.seed
    seed["HOME"] = root.path
    seed["ZDOTDIR"] = root.path
    let helper = try script(
      "capture",
      #"printf '\000%s\000PATH=%s\000HTTPS_PROXY=%s\000ORCA_BAD=discard\000%s\000' "$LOOM_CAPTURE_MARKER" "$PATH" "$HTTPS_PROXY" "$LOOM_CAPTURE_MARKER""#
    )
    let snapshot = ShellEnvironment.capture(shell: "/bin/zsh", seed: seed, helper: helper)
    XCTAssertEqual(snapshot.values["HTTPS_PROXY"], "one\ntwo")
    XCTAssertNil(snapshot.values["ORCA_BAD"])
    XCTAssertEqual(
      Agent.claude.locate(path: nil, environment: snapshot),
      bin.appendingPathComponent("claude").path)
    let child = try snapshot.child(.codex, executable: stub, cwd: root)
    XCTAssertTrue(child["PATH"]!.contains(bin.path))
  }

  func testInteractiveZshRescanFindsVersionManagerPath() throws {
    let bin = root.appendingPathComponent("custom node")
    try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
    let stub = try script("stub", "exit 0")
    try FileManager.default.createSymbolicLink(
      at: bin.appendingPathComponent("opencode"), withDestinationURL: stub)
    try "export PATH=\"$HOME/custom node:$PATH\"".write(
      to: root.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
    var seed = LaunchEnvironment.seed
    seed["HOME"] = root.path
    seed["ZDOTDIR"] = root.path
    let helper = try script(
      "capture",
      #"printf '\000%s\000PATH=%s\000%s\000' "$LOOM_CAPTURE_MARKER" "$PATH" "$LOOM_CAPTURE_MARKER""#
    )
    let snapshot = ShellEnvironment.capture(
      shell: "/bin/zsh", seed: seed, helper: helper, forceInteractive: true)
    XCTAssertEqual(snapshot.source, "interactive-login")
    XCTAssertEqual(
      Agent.opencode.locate(path: nil, environment: snapshot),
      bin.appendingPathComponent("opencode").path)
  }
  func testTimeoutBoundAndDescendantCleanup() throws {
    let marker = root.appendingPathComponent("pid")
    // Use the system shell so first-launch checks on a freshly written executable
    // cannot consume the timeout before the descendant fixture has started.
    try #"sleep 30 & echo $! > "$HOME/pid"; wait"#.write(
      to: root.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
    var seed = LaunchEnvironment.seed
    seed["HOME"] = root.path
    seed["ZDOTDIR"] = root.path
    let start = ProcessInfo.processInfo.systemUptime
    let snapshot = ShellEnvironment.capture(
      shell: "/bin/zsh", seed: seed, helper: URL(fileURLWithPath: "/usr/bin/true"), budget: 0.75)
    XCTAssertEqual(snapshot.source, "fallback")
    XCTAssertNotNil(snapshot.warning)
    XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - start, 2)
    let pid = try XCTUnwrap(
      Int32(try String(contentsOf: marker).trimmingCharacters(in: .whitespacesAndNewlines)))
    for _ in 0..<100 where kill(pid, 0) == 0 { usleep(10_000) }
    XCTAssertNotEqual(kill(pid, 0), 0)
  }

  func testUnframedOrOversizedCaptureFallsBack() throws {
    for body in ["echo welcome", "/usr/bin/head -c 300000 /dev/zero"] {
      let shell = try script("sh", body)
      let snapshot = ShellEnvironment.capture(
        shell: shell.path, seed: LaunchEnvironment.seed, helper: shell, budget: 1)
      XCTAssertEqual(snapshot.source, "fallback")
    }
  }

  func testClaudeCredentialSourceIsAtomic() throws {
    let settings = [
      "env": [
        "ANTHROPIC_BASE_URL": "http://127.0.0.1:1234", "ANTHROPIC_AUTH_TOKEN": "settings-fixture",
      ]
    ]
    try JSONSerialization.data(withJSONObject: settings).write(
      to: root.appendingPathComponent("settings.json"))
    var trusted = LaunchEnvironment.seed
    trusted["CLAUDE_CONFIG_DIR"] = root.path
    func child(_ values: [String: String]) throws -> [String: String] {
      try LaunchEnvironment(source: "login-shell", capturedAt: Date(), warning: nil, values: values)
        .child(.claude, executable: URL(fileURLWithPath: "/bin/true"), cwd: root)
    }
    XCTAssertEqual(try child(trusted)["ANTHROPIC_AUTH_TOKEN"], "settings-fixture")
    let terminal = LaunchEnvironment.terminal(
      trusted.merging([
        "ANTHROPIC_AUTH_TOKEN": "terminal-fixture", "ANTHROPIC_BASE_URL": "http://127.0.0.1:4321",
        "CLAUDECODE": "1", "ORCA_SESSION": "bad",
      ]) { _, new in new })
    let explicit = try child(terminal.values)
    XCTAssertEqual(explicit["ANTHROPIC_BASE_URL"], "http://127.0.0.1:4321")
    XCTAssertEqual(explicit["ANTHROPIC_AUTH_TOKEN"], "terminal-fixture")
    XCTAssertNil(explicit["CLAUDECODE"])
    XCTAssertNil(explicit["ORCA_SESSION"])
    trusted["ANTHROPIC_BASE_URL"] = "http://127.0.0.1:4321"
    XCTAssertThrowsError(try child(trusted))
  }
  func testMockGatewaysUsingInstalledClaude() throws {
    let parent = ProcessInfo.processInfo.environment
    guard let good = parent["LOOM_P0_GOOD_ENDPOINT"], let binary = parent["LOOM_P0_CLAUDE"] else {
      throw XCTSkip("Optional two-loopback test; run scripts/p0-provider-check.py")
    }
    let config = root.appendingPathComponent(".claude")
    try FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
    let settings = [
      "env": ["ANTHROPIC_BASE_URL": good, "ANTHROPIC_AUTH_TOKEN": "loom-user-fixture"]
    ]
    try JSONSerialization.data(withJSONObject: settings).write(
      to: config.appendingPathComponent("settings.json"))
    var seed = LaunchEnvironment.seed
    seed["HOME"] = root.path
    let helper = try script(
      "capture",
      #"printf '\000%s\000PATH=%s\000%s\000' "$LOOM_CAPTURE_MARKER" "$PATH" "$LOOM_CAPTURE_MARKER""#
    )
    let snap = ShellEnvironment.capture(shell: "/bin/bash", seed: seed, helper: helper)
    XCTAssertTrue(["login-shell", "interactive-login"].contains(snap.source))
    let url = URL(fileURLWithPath: binary)
    let child = try snap.child(.claude, executable: url, cwd: root)
    XCTAssertEqual(child["ANTHROPIC_BASE_URL"], good)
    XCTAssertTrue(child["ANTHROPIC_AUTH_TOKEN"] == "loom-user-fixture")
    XCTAssertNil(child["CLAUDE_CODE_OAUTH_TOKEN"])
    let p = Process()
    let out = Pipe()
    p.executableURL = url
    p.currentDirectoryURL = root
    p.environment = child
    p.arguments = [
      "-p", "--output-format", "text", "--restricted", "--safe-mode", "--strict-mcp-config",
      "--tools", "", "--", "Reply OK only.",
    ]
    p.standardInput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    p.standardOutput = out
    try p.run()
    let limit = Date().addingTimeInterval(35)
    while p.isRunning && Date() < limit { Thread.sleep(forTimeInterval: 0.05) }
    if p.isRunning { p.terminate() }
    p.waitUntilExit()
    XCTAssertEqual(p.terminationStatus, 0)
    XCTAssertTrue(
      String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).contains("OK")
    )
  }

}
