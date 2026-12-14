import CryptoKit
import Darwin
import Foundation
import LoomSystem
import SwiftTerm

// One native terminal session hosted by loomd: the PTY child, an off-screen SwiftTerm buffer
// for snapshots, and attach/detach of viewing clients.

public struct TerminalInfo: Codable, Identifiable, Sendable {
  public let id, run, agent, directory: String
  public let login: Bool
  public var status: String
  public var exitCode: Int?
  public var attached: Bool
}

public struct TerminalOutput: Codable, Sendable {
  public let bytes: Data
  public let next: Int
  public let snapshot: Bool
  public let exitCode: Int?
  public let status: String
}

// SwiftTerm also runs at the PTY owner so a detached TUI still receives device
// replies. Only input, never an emulated device reply, is sent by the AppKit view.
private final class TerminalScreen: TerminalDelegate {
  var reply = Data()
  var status: String { nativeStatus ?? hookStatus ?? "unknown" }
  var nativeStatus: String?
  var hookStatus: String?
  var hookKey: String?
  // SwiftTerm shares color/attribute caches between emulators in one process.
  static let emulatorLock = NSLock()
  private var cursorVisible = true
  lazy var terminal: Terminal = {
    let t = Terminal(delegate: self, options: TerminalOptions(cols: 80, rows: 24, scrollback: 0))
    t.registerOscHandler(code: 7501) { [weak self] bytes in self?.reported(bytes) }
    return t
  }()
  init(hookKey: String?) {
    self.hookKey = hookKey
  }
  func send(source: Terminal, data: ArraySlice<UInt8>) {
    if reply.count + data.count <= 65536 { reply.append(contentsOf: data) }
  }
  func showCursor(source: Terminal) { cursorVisible = true }
  func hideCursor(source: Terminal) { cursorVisible = false }
  func isProcessTrusted(source: Terminal) -> Bool { false }

  private func reported(_ bytes: ArraySlice<UInt8>) {
    guard bytes.count <= 8192, let text = String(bytes: bytes, encoding: .utf8) else { return }
    var fields = [Substring: Substring]()
    for pair in text.split(separator: ":") {
      let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count == 2, fields.updateValue(parts[1], forKey: parts[0]) == nil else { return }
    }
    guard (fields["id"] ?? "").isEmpty, let word = fields["state"],
      ["idle", "working", "done", "blocked", "error", "clear"].contains(word)
    else { return }
    let state = word == "clear" ? nil : String(word)
    guard fields["loom"] == nil else { return }
    nativeStatus = state
  }

  // A lagging/new viewer can reconstruct the visible text grid even after its
  // offset rolls off the byte window. Repaint uses cursor positions for wide glyphs.
  func snapshot() -> Data {
    let t = terminal
    var ansi = "\u{1b}c"
    if t.isCurrentBufferAlternate { ansi += "\u{1b}[?1049h" }
    var last: Attribute?
    for row in 0..<t.rows {
      ansi += "\u{1b}[\(row + 1);1H"
      var col = 0
      while col < t.cols {
        guard let cell = t.getCharData(col: col, row: row) else { break }
        if last != cell.attribute {
          ansi += Self.rendition(cell.attribute)
          last = cell.attribute
        }
        let character = t.getCharacter(for: cell)
        ansi.append(character == "\0" ? " " : character)
        col += max(1, Int(cell.width))
      }
    }
    let cursor = t.getCursorLocation()
    ansi += Self.rendition(t.currentAttribute)
    ansi += "\u{1b}[\(t.buffer.scrollTop+1);\(t.buffer.scrollBottom+1)r"
    switch t.mouseMode {
    case .off: break
    case .x10: ansi += "\u{1b}[?9h"
    case .vt200: ansi += "\u{1b}[?1000h"
    case .buttonEventTracking: ansi += "\u{1b}[?1002h"
    case .anyEvent: ansi += "\u{1b}[?1003h"
    }
    ansi += "\u{1b}[\(cursor.y + 1);\(cursor.x + 1)H"
    if !cursorVisible { ansi += "\u{1b}[?25l" }
    if t.applicationCursor { ansi += "\u{1b}[?1h" }
    if t.bracketedPasteMode { ansi += "\u{1b}[?2004h" }
    return Data(ansi.utf8)
  }
  private static func rendition(_ a: Attribute) -> String {
    var codes = ["0"]
    let styles: [(CharacterStyle, String)] = [
      (.bold, "1"), (.dim, "2"), (.italic, "3"), (.underline, "4"), (.blink, "5"), (.inverse, "7"),
      (.invisible, "8"), (.crossedOut, "9"),
    ]
    for (flag, code) in styles where a.style.contains(flag) { codes.append(code) }
    for (color, prefix) in [(a.fg, "38"), (a.bg, "48")] {
      switch color {
      case .ansi256(let n): codes += [prefix, "5", String(n)]
      case .trueColor(let r, let g, let b): codes += [prefix, "2", String(r), String(g), String(b)]
      default: break
      }
    }
    return "\u{1b}[" + codes.joined(separator: ";") + "m"
  }
}

final class TerminalSession {
  private let condition = NSCondition()
  private var info: TerminalInfo
  private let screen: TerminalScreen
  private let fd, pid: Int32
  private var history = Data()
  private var end = 0
  private var lastResize = 0
  private var lastContact = ProcessInfo.processInfo.systemUptime
  private var pending = Data()
  private var attachment: String?
  private var inputOffset = 0
  private var previousWrite: (offset: Int, digest: SHA256.Digest)?
  private let onDetach: () -> Void
  private let onExit: (Int) -> Void
  private var stopping = false
  private static let window = 512 * 1024

  init(
    info: TerminalInfo, executable: URL, arguments: [String], env: [String: String],
    hookKey: String?, onDetach: @escaping () -> Void, onExit: @escaping (Int) -> Void
  ) throws {
    self.info = info
    self.onExit = onExit
    self.onDetach = onDetach
    screen = TerminalScreen(hookKey: hookKey)
    let helper = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
    let argv =
      ([helper, "--loom-pty-supervise", String(getpid()), executable.path] + arguments).map {
        strdup($0)
      } + [nil]
    let envp = env.map { strdup($0.key + "=" + $0.value) } + [nil]
    defer {
      argv.forEach { free($0) }
      envp.forEach { free($0) }
    }
    var master: Int32 = -1
    var child: Int32 = -1
    let error = loom_terminal_spawn(info.directory, argv, envp, 80, 24, &master, &child)
    guard error == 0 else {
      throw LoomError("Cannot open PTY: " + String(cString: strerror(error)))
    }
    fd = master
    pid = child
    DispatchQueue.global(qos: .userInitiated).async { self.pump() }
  }
  func describe() -> TerminalInfo {
    condition.withLock {
      var value = info
      value.status = screen.status
      value.attached = attachment != nil
      return value
    }
  }
  func attach(_ token: String) throws -> Int {
    try condition.withLock {
      guard UUID(uuidString: token) != nil else { throw LoomError("Invalid terminal attachment") }
      lastContact = ProcessInfo.processInfo.systemUptime
      if attachment != token {
        attachment = token
        inputOffset = 0
        previousWrite = nil
      }
      condition.broadcast()
      return end
    }
  }
  func detach(_ token: String) -> Bool {
    condition.withLock {
      guard attachment == token else { return false }
      attachment = nil
      previousWrite = nil
      condition.broadcast()
      return true
    }
  }
  private func check(_ token: String) throws {
    guard attachment == token else { throw LoomError("此终端已断开或已在另一窗口接入。") }
    lastContact = ProcessInfo.processInfo.systemUptime
  }
  func read(_ token: String, offset: Int) throws -> TerminalOutput {
    condition.lock()
    defer { condition.unlock() }
    try check(token)
    guard offset >= 0, offset <= end else { throw LoomError("Invalid terminal offset") }
    if offset == end && info.exitCode == nil {
      _ = condition.wait(until: Date(timeIntervalSinceNow: 0.35))
      try check(token)
    }
    let base = end - history.count
    if offset < max(base, lastResize) {
      return TerminalOutput(
        bytes: TerminalScreen.emulatorLock.withLock { screen.snapshot() }, next: end,
        snapshot: true, exitCode: info.exitCode, status: screen.status)
    }
    let count = min(end - offset, 65536)
    let start = history.startIndex + offset - base
    return TerminalOutput(
      bytes: history.subdata(in: start..<(start + count)), next: offset + count, snapshot: false,
      exitCode: offset + count == end ? info.exitCode : nil, status: screen.status)
  }
  func input(_ token: String, offset: Int, data: Data) throws {
    try condition.withLock {
      try check(token)
      guard !data.isEmpty, data.count <= 65536 else {
        throw LoomError("Invalid terminal input size")
      }
      let digest = SHA256.hash(data: data)
      if let previousWrite, previousWrite.offset == offset && previousWrite.digest == digest {
        return
      }
      guard offset == inputOffset, !stopping, info.exitCode == nil,
        pending.count + data.count <= 256 * 1024
      else { throw LoomError("Terminal input is closed, out of order or full") }
      pending.append(data)
      previousWrite = (offset, digest)
      inputOffset += data.count
      flushInput()
    }
  }
  func resize(_ token: String, columns: Int, rows: Int) throws {
    try condition.withLock {
      try check(token)
      guard (2...400).contains(columns), (1...160).contains(rows) else {
        throw LoomError("Invalid terminal size")
      }
      if info.exitCode != nil { return }
      guard loom_terminal_resize(fd, Int32(columns), Int32(rows)) == 0 else {
        throw LoomError("Cannot resize PTY")
      }
      TerminalScreen.emulatorLock.withLock {
        if columns != screen.terminal.cols || rows != screen.terminal.rows {
          lastResize = end
          screen.terminal.resize(cols: columns, rows: rows)
        }
      }
    }
  }
  func reportHook(run: String, key: String, state: String) -> Bool {
    condition.withLock {
      guard info.run == run, screen.hookKey == key, info.exitCode == nil,
        ["working", "blocked", "done"].contains(state)
      else { return false }
      screen.hookStatus = state
      condition.broadcast()
      return true
    }
  }
  func revokeHook() {
    condition.withLock {
      screen.hookKey = nil
      screen.hookStatus = nil
    }
  }
  func stop() {
    condition.withLock {
      if info.exitCode == nil && !stopping {
        stopping = true
        kill(pid, SIGTERM)
      }
    }
  }
  private func drain() {
    var chunk = [UInt8](repeating: 0, count: 16384)
    for _ in 0..<16 {
      let n = Darwin.read(fd, &chunk, chunk.count)
      if n < 0 && errno == EINTR { continue }
      guard n > 0 else { break }
      let slice = chunk.prefix(n)
      TerminalScreen.emulatorLock.withLock { screen.terminal.feed(buffer: slice) }
      history.append(contentsOf: slice)
      end += n
      if history.count > Self.window + 65536 { history = Data(history.suffix(Self.window)) }
      if pending.count + screen.reply.count <= 256 * 1024 { pending.append(screen.reply) }
      screen.reply.removeAll(keepingCapacity: true)
      condition.broadcast()
    }
  }
  private func flushInput() {
    guard !pending.isEmpty else { return }
    let n = pending.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
    if n > 0 { pending.removeFirst(n) }
  }
  private func pump() {
    while true {
      let events = condition.withLock { pending.isEmpty ? POLLIN : POLLIN | POLLOUT }
      var check = pollfd(fd: fd, events: Int16(events), revents: 0)
      _ = poll(&check, 1, 250)
      condition.lock()
      drain()
      flushInput()
      if attachment != nil, ProcessInfo.processInfo.systemUptime - lastContact > 10 {
        attachment = nil
        previousWrite = nil
        onDetach()
      }
      var status: Int32 = 0
      let waited = waitpid(pid, &status, WNOHANG)
      if waited == pid || (waited < 0 && errno == ECHILD) {
        drain()
        close(fd)
        info.exitCode =
          waited == pid ? ((status & 127) == 0 ? Int(status >> 8) : 128 + Int(status & 127)) : 1
        pending.removeAll()
        previousWrite = nil
        condition.broadcast()
        let code = info.exitCode!
        condition.unlock()
        onExit(code)
        return
      }
      condition.unlock()
    }
  }
}
