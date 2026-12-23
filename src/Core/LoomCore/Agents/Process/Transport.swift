import Darwin
import Foundation
import LoomSystem

// Child-process plumbing shared by every adapter: the supervisor entry hook, cooperative
// cancellation, and Transport, a line-delimited JSON pipe with byte budgets and graceful stop.

public func superviseIfRequested() {
  terminalHookIfRequested()
  LaunchEnvironment.dumpIfRequested()
  let args = CommandLine.arguments
  guard args.count >= 4, ["--loom-supervise", "--loom-pty-supervise"].contains(args[1]),
    let parent = Int32(args[2])
  else { return }
  let pointers = args.dropFirst(3).map { strdup($0) } + [nil]
  if args[1] == "--loom-pty-supervise" { exit(loom_terminal_supervise(parent, pointers)) }
  exit(loom_supervise(parent, pointers))
}

public final class Cancellation: @unchecked Sendable {
  private let lock = NSLock()
  private var requested = false
  public init() {}
  public func cancel() { lock.withLock { requested = true } }
  var isCancelled: Bool { lock.withLock { requested } }
}
enum Stop: Error { case cancelled, agentCancelled, timeout, disconnected }
typealias JSON = [String: Any]

/// Waits for a child from any thread. `Process.waitUntilExit()` can wait forever when another
/// thread started the process, and an Agent kept from the last turn is closed by the next one.
final class ChildExit: @unchecked Sendable {
  private let done = DispatchGroup()
  /// Call before the process runs.
  init(of process: Process) {
    done.enter()
    process.terminationHandler = { [done] _ in done.leave() }
  }
  /// For a process that started; one that never ran does not exit.
  func wait() { done.wait() }
}

/// The worker thread exclusively owns the pipes. poll keeps cancellation responsive even when the CLI is silent.
final class Transport {
  private let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
  private let exit: ChildExit
  private var buffer = Data()
  private var protocolBytes = 0
  private var inbox: PipeInbox!
  private var closed = false
  var lastDiagnostic: String { inbox.lastDiagnostic }
  var isAlive: Bool { !closed && process.isRunning && inbox.connected }
  var pid: Int32 { process.processIdentifier }
  func resetBudget() { protocolBytes = buffer.count }
  init(
    agent: Agent, executable: URL, arguments: [String], cwd: URL,
    snapshot: LaunchEnvironment, environment: [String: String] = [:]
  ) throws {
    signal(SIGPIPE, SIG_IGN)
    exit = ChildExit(of: process)
    process.executableURL =
      Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
    process.arguments =
      ["--loom-supervise", String(getpid()), executable.path] + arguments
    process.currentDirectoryURL = cwd
    process.standardInput = input
    process.standardOutput = output
    process.standardError = errors
    let env = try snapshot.child(agent, executable: executable, cwd: cwd)
    process.environment = env.merging(environment) { _, override in override }
    try process.run()
    for fd in [
      output.fileHandleForReading.fileDescriptor, errors.fileHandleForReading.fileDescriptor,
      input.fileHandleForWriting.fileDescriptor,
    ] {
      _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
    }
    inbox = PipeInbox(
      output: output.fileHandleForReading.fileDescriptor,
      errors: errors.fileHandleForReading.fileDescriptor)
  }
  private(set) var interruptReason: Stop?
  private var interruptDeadline: TimeInterval = 0

  /// Keep routing frames through the adapter until its terminal frame or the grace deadline.
  func beginStopping(_ reason: Stop, request: (() throws -> Void)?) throws {
    let now = ProcessInfo.processInfo.systemUptime
    if let interruptReason {
      if now >= interruptDeadline { throw interruptReason }
      return
    }
    guard let request else { throw reason }
    interruptReason = reason
    interruptDeadline = now + 0.45
    do { try request() } catch { throw reason }
  }
  func close() {
    guard !closed else { return }
    closed = true
    inbox.close()
    try? input.fileHandleForWriting.close()
    if process.isRunning { process.terminate() }
    exit.wait()
  }
  func send(_ object: JSON) throws {
    var data = try JSONSerialization.data(withJSONObject: object)
    data.append(10)
    try write(data)
  }
  func writePrompt(_ text: String) throws {
    try write(Data(text.utf8))
    try input.fileHandleForWriting.close()
  }
  private func write(_ data: Data) throws {
    try data.withUnsafeBytes { ptr in
      let fd = input.fileHandleForWriting.fileDescriptor
      var offset = 0
      let until = ProcessInfo.processInfo.systemUptime + 3
      while offset < ptr.count {
        let n = Darwin.write(fd, ptr.baseAddress!.advanced(by: offset), ptr.count - offset)
        if n > 0 {
          offset += n
          continue
        }
        guard errno == EAGAIN || errno == EINTR, ProcessInfo.processInfo.systemUptime < until else {
          throw Stop.disconnected
        }
        var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        _ = poll(&p, 1, 50)
      }
    }
  }
  func next() throws -> JSON? {
    if let line = try popLine() { return line }
    try readChunk()
    return try popLine()
  }
  func collectOutput(check: () throws -> Void) throws -> Data {
    let (body, status) = try commandResult(check: check)
    guard status == 0 else {
      throw LoomError(lastDiagnostic.isEmpty ? "Agent command failed" : lastDiagnostic)
    }
    return body
  }
  func commandResult(check: () throws -> Void) throws -> (Data, Int32) {
    try input.fileHandleForWriting.close()
    while true {
      try check()
      do { try readChunk(command: true) } catch Stop.disconnected { break }
    }
    while process.isRunning {
      try check()
      Thread.sleep(forTimeInterval: 0.02)
    }
    return (buffer, process.terminationStatus)
  }
  func requireSuccess(check: () throws -> Void) throws {
    while process.isRunning {
      try check()
      Thread.sleep(forTimeInterval: 0.02)
    }
    guard process.terminationStatus == 0 else {
      throw LoomError(
        lastDiagnostic.isEmpty
          ? "Agent exited with status " + String(process.terminationStatus) : lastDiagnostic)
    }
  }
  private func readChunk(command: Bool = false) throws {
    do {
      let chunk = try inbox.take(command: command)
      protocolBytes += chunk.count
      buffer.append(chunk)
      guard buffer.count <= 8_388_608, protocolBytes <= 64 * 1024 * 1024 else {
        throw LoomError("Agent output exceeded limit")
      }
    } catch Stop.disconnected {
      if !command && Diagnostic.specific.contains(lastDiagnostic) {
        throw LoomError(lastDiagnostic)
      }
      throw Stop.disconnected
    }
  }
  private func popLine() throws -> JSON? {
    guard let end = buffer.firstIndex(of: 10) else { return nil }
    let line = buffer[..<end]
    buffer.removeSubrange(...end)
    guard let object = try JSONSerialization.jsonObject(with: line) as? JSON else {
      throw LoomError("Invalid agent protocol message")
    }
    return object
  }
}

// Store a category instead of third-party stderr, which can include credentials and prompt text.
func safeDiagnostic(_ raw: String) -> String {
  let s = raw.lowercased()
  if s.contains("not logged in") { return Diagnostic.notLoggedIn }
  if ["command not found", "enoent"].contains(where: s.contains) { return Diagnostic.missingCLI }
  if ["unknown option", "unexpected argument", "unrecognized option", "unsupported protocol"]
    .contains(where: s.contains)
  {
    return Diagnostic.outdatedCLI
  }
  if ["401", "403", "authentication", "unauthorized", "log in", "login", "api key"].contains(
    where: s.contains)
  {
    return Diagnostic.auth
  }
  if ["429", "rate limit", "quota", "credit"].contains(where: s.contains) {
    return Diagnostic.quota
  }
  if ["model not found", "invalid model", "model is not supported", "unknown model"].contains(
    where: s.contains)
  {
    return Diagnostic.model
  }
  if ["connection", "network", "timeout", "502", "503"].contains(where: s.contains) {
    return Diagnostic.network
  }
  return Diagnostic.generic
}

// Claude's restricted mode skips user settings. Carry just the user's model provider into
// the child environment; never import project settings, plugins, hooks or general env.
func applyClaudeProvider(to env: inout [String: String]) throws {
  let connection = [
    "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL", "CLAUDE_CODE_OAUTH_TOKEN",
  ]
  guard connection.allSatisfy({ env[$0] == nil }) else { return }
  let base =
    env["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
    ?? URL(fileURLWithPath: env["HOME"] ?? NSHomeDirectory()).appendingPathComponent(".claude")
  let file = base.appendingPathComponent("settings.json")
  guard FileManager.default.fileExists(atPath: file.path) else { return }
  guard let settings = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? JSON,
    let provider = settings["env"] as? JSON
  else { return }
  let models = [
    "ANTHROPIC_MODEL", "ANTHROPIC_DEFAULT_HAIKU_MODEL", "ANTHROPIC_DEFAULT_SONNET_MODEL",
    "ANTHROPIC_DEFAULT_OPUS_MODEL", "ANTHROPIC_SMALL_FAST_MODEL",
  ]
  for key in connection + models { if let value = provider[key] as? String { env[key] = value } }
}
