import Darwin
import Foundation
import LoomSystem

public func superviseIfRequested() {
  LaunchEnvironment.dumpIfRequested()
  let args = CommandLine.arguments
  guard args.count >= 4, args[1] == "--loom-supervise", let parent = Int32(args[2]) else { return }
  let pointers = args.dropFirst(3).map { strdup($0) } + [nil]
  exit(loom_supervise(parent, pointers))
}

public final class Cancellation: @unchecked Sendable {
  private let lock = NSLock()
  private var requested = false
  public init() {}
  public func cancel() { lock.withLock { requested = true } }
  var isCancelled: Bool { lock.withLock { requested } }
}
enum Stop: Error { case cancelled, timeout, disconnected }
typealias JSON = [String: Any]

/// The worker thread exclusively owns the pipes. poll keeps cancellation responsive even when the CLI is silent.
final class Transport {
  private let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
  private var buffer = Data()
  private var protocolBytes = 0
  private(set) var lastDiagnostic = ""
  init(
    agent: Agent, executable: URL, arguments: [String], cwd: URL,
    snapshot: LaunchEnvironment, environment: [String: String] = [:]
  ) throws {
    signal(SIGPIPE, SIG_IGN)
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
    try? input.fileHandleForWriting.close()
    if process.isRunning { process.terminate() }
    process.waitUntilExit()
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
    var fds = [
      pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0),
      pollfd(fd: errors.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0),
    ]
    let ready = poll(&fds, 2, 75)
    if ready < 0 && errno != EINTR { throw Stop.disconnected }
    var bytes = [UInt8](repeating: 0, count: 32768)
    if fds[1].revents != 0 {
      let n = read(fds[1].fd, &bytes, bytes.count)
      if n > 0 { lastDiagnostic = safeDiagnostic(String(decoding: bytes.prefix(n), as: UTF8.self)) }
    }
    if fds[0].revents != 0 {
      let n = read(fds[0].fd, &bytes, bytes.count)
      if n > 0 {
        buffer.append(contentsOf: bytes.prefix(n))
        protocolBytes += n
        guard buffer.count <= 8_388_608, protocolBytes <= 64 * 1024 * 1024 else {
          throw LoomError("Agent output exceeded limit")
        }
      } else if n == 0 {
        if command { throw Stop.disconnected }
        if [
          "Agent authentication or access failed", "Agent quota or rate limit reached",
          "Agent connection unavailable",
        ].contains(lastDiagnostic) {
          throw LoomError(lastDiagnostic)
        }
        throw Stop.disconnected
      }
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
  if s.contains("not logged in") { return "Agent is not logged in" }
  if ["401", "403", "authentication", "unauthorized", "log in", "login", "api key"].contains(
    where: s.contains)
  {
    return "Agent authentication or access failed"
  }
  if ["429", "rate limit", "quota", "credit"].contains(where: s.contains) {
    return "Agent quota or rate limit reached"
  }
  if ["connection", "network", "timeout", "502", "503"].contains(where: s.contains) {
    return "Agent connection unavailable"
  }
  return "Agent reported an error"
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
