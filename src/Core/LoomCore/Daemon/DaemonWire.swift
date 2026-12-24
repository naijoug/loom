import Darwin
import Foundation
import LoomSystem
import ServiceManagement

// Handshake + one bounded request per connection. Subscriptions use a durable
// cursor and bounded long polls; slow readers only hold their own socket worker.
let wireLimit = 16 * 1024 * 1024
typealias Fields = [String: String]
extension Dictionary where Key == String, Value == String {
  func field(_ name: String) throws -> String {
    guard let value = self[name], !value.isEmpty else { throw LoomError("Missing " + name) }
    return value
  }
}
func wireValue<T: Encodable>(_ value: T) throws -> Any {
  try JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: .fragmentsAllowed)
}
func wireDecode<T: Decodable>(_ type: T.Type, _ value: Any) throws -> T {
  try JSONDecoder().decode(
    type, from: JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed))
}
private struct LostConnection: LocalizedError {
  var errorDescription: String? { "Local runtime disconnected" }
}
final class LocalSocket {
  var limit = wireLimit
  let fd: Int32
  private var buffer = Data()
  init(_ fd: Int32) { self.fd = fd }
  deinit { close(fd) }
  func send(_ frame: [String: Any]) throws {
    var bytes = try JSONSerialization.data(withJSONObject: frame)
    guard bytes.count < limit else { throw LoomError("RPC frame too large") }
    bytes.append(10)
    try bytes.withUnsafeBytes { raw in
      var offset = 0
      while offset < raw.count {
        let n = Darwin.write(fd, raw.baseAddress!.advanced(by: offset), raw.count - offset)
        if n < 0 && errno == EINTR { continue }
        guard n > 0 else { throw LostConnection() }
        offset += n
      }
    }
  }
  func receive() throws -> [String: Any] {
    var bytes = [UInt8](repeating: 0, count: 16384)
    var checked = buffer.startIndex
    while true {
      if let split = buffer[checked...].firstIndex(of: 10) {
        let line = buffer.prefix(upTo: split)
        guard line.count < limit,
          let obj = try JSONSerialization.jsonObject(with: line) as? [String: Any]
        else {
          throw LoomError("Invalid RPC frame")
        }
        buffer.removeSubrange(...split)
        return obj
      }
      guard buffer.count < limit else { throw LoomError("RPC frame too large") }
      checked = buffer.endIndex
      let n = Darwin.read(fd, &bytes, bytes.count)
      if n < 0 && errno == EINTR { continue }
      guard n > 0 else { throw LostConnection() }
      buffer.append(contentsOf: bytes.prefix(n))
    }
  }
  func call(_ method: String, params: Fields, environment: LaunchEnvironment? = nil) throws -> Any {
    let id = UUID().uuidString
    var request: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
    if let environment { request["environment"] = try wireValue(environment.forDaemon) }
    try send(request)
    let reply = try receive()
    guard reply["jsonrpc"] as? String == "2.0", reply["id"] as? String == id else {
      throw LoomError("Invalid RPC response")
    }
    if let error = reply["error"] as? [String: Any] {
      throw LoomError(error["message"] as? String ?? "Runtime request failed")
    }
    guard let result = reply["result"] else { throw LoomError("Missing RPC result") }
    return result
  }
}
/// The LaunchAgent bundled with an installed Loom.app, as macOS reports it.
struct BackgroundService {
  static let label = "com.naijoug.loom.loomd"
  let status: () -> SMAppService.Status
  let register: () throws -> Void

  /// Nil outside an app in an Applications folder, and for a custom data directory.
  static let installed: BackgroundService? = {
    let bundle = Bundle.main
    let installDirs = FileManager.default.urls(
      for: .applicationDirectory, in: [.userDomainMask, .localDomainMask])
    guard bundle.bundleURL.pathExtension == "app",
      installDirs.contains(where: { bundle.bundleURL.path.hasPrefix($0.path + "/") }),
      ProcessInfo.processInfo.environment["LOOM_DATA_DIR"] == nil
    else { return nil }
    let service = SMAppService.agent(plistName: "\(label).plist")
    return BackgroundService(status: { service.status }, register: { try service.register() })
  }()

  /// Returns false when launchd will not start loomd: macOS cannot register the agent (for
  /// example an ad-hoc signed local build) or the user has not allowed it in Login Items.
  /// The caller then starts the bundled helper directly.
  func enable() -> Bool {
    // An app macOS has never seen reports `.notFound` until its first registration.
    if [.notRegistered, .notFound].contains(status()) { try? register() }
    return status() == .enabled
  }
}
public final class DaemonClient: @unchecked Sendable {
  let profile: DaemonProfile
  private let explicitBase: Bool
  private let service: BackgroundService?
  private let helper: URL?
  private let lock = NSLock()
  private var snapshot = LaunchEnvironment.fast
  public convenience init(base: URL? = nil) throws {
    try self.init(base: base, service: .installed, helper: Self.bundledHelper)
  }
  init(base: URL?, service: BackgroundService?, helper: URL?) throws {
    explicitBase = base != nil
    self.service = service
    self.helper = helper
    profile = try DaemonProfile(base: base)
  }
  /// True when loomd works but macOS will not start it at login until the user allows Loom
  /// in Login Items.
  public static var needsLoginItemApproval: Bool {
    BackgroundService.installed?.status() == .requiresApproval
  }
  public func useEnvironment(_ env: LaunchEnvironment) { lock.withLock { snapshot = env } }
  var environment: LaunchEnvironment { lock.withLock { snapshot } }

  private func connect() throws -> (socket: LocalSocket, capabilities: Set<String>) {
    var fd = loom_socket_connect(profile.socket)
    if fd < 0 {
      guard errno == ENOENT || errno == ECONNREFUSED else {
        throw LoomError("Cannot connect to private runtime socket")
      }
      let helper = try startHelper()
      var startupError: String?
      for _ in 0..<750 {
        fd = loom_socket_connect(profile.socket)
        if fd >= 0 { break }
        if let helper, !helper.isRunning, startupError == nil,
          let pipe = helper.standardError as? Pipe
        {
          let data = pipe.fileHandleForReading.readDataToEndOfFile()
          startupError = String(decoding: data.prefix(2048), as: UTF8.self).trimmingCharacters(
            in: .whitespacesAndNewlines)
          if let message = startupError, message != profileBusyMessage {
            throw LoomError(message.isEmpty ? "loomd exited during startup" : message)
          }
        }
        Thread.sleep(forTimeInterval: 0.04)
      }
    }
    guard fd >= 0 else {
      throw LoomError(
        "Cannot start loomd. Close older Loom clients and run loomd in the foreground for diagnostics."
      )
    }
    let socket = LocalSocket(fd)
    let hello = try socket.call(
      "hello",
      params: ["major": "1", "frameLimit": String(wireLimit)].merging(LoomVersion.current.fields) {
        a, _ in a
      })
    guard let info = hello as? Fields, info["major"] == "1", info["profile"] == profile.root.path
    else {
      throw LoomError("Incompatible Loom runtime. Update both clients and loomd.")
    }
    let capabilities = (info["capabilities"] ?? "").split(separator: ",").map(String.init)
    return (socket, Set(capabilities))
  }
  /// The normal polling request already negotiated capabilities on this socket.
  public func revisionWithCapabilities() throws -> (revision: String, capabilities: Set<String>) {
    try rpcWithCapabilities("revision", [:], env: nil, requiring: [])
  }
  private static var bundledHelper: URL? {
    // Resolve symlinks: `loom` is usually run through a link into Loom.app/Contents/Helpers.
    let dir = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0]))
      .resolvingSymlinksInPath().deletingLastPathComponent()
    return [
      dir.appendingPathComponent("loomd"),
      dir.appendingPathComponent("../Library/LaunchServices/loomd"),
    ].first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }
  private func startHelper() throws -> Process? {
    if let service, service.enable() { return nil }
    guard let helper else {
      throw LoomError("Start loomd for this profile, or install loomd alongside loom.")
    }
    let p = Process()
    p.executableURL = helper
    p.arguments = ["--profile", profile.legacy.path]
    var helperEnvironment = ProcessInfo.processInfo.environment.filter {
      ["PATH", "LANG", "LC_ALL", "TMPDIR", "HOME", "USER", "LOGNAME", "SHELL"].contains($0.key)
        || $0.key.hasPrefix("LOOM_")
    }
    if explicitBase { helperEnvironment["LOOM_DATA_DIR"] = profile.legacy.path }
    p.environment = helperEnvironment
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = FileHandle.nullDevice
    p.standardError = Pipe()
    try p.run()
    return p
  }
  func rpc<T: Decodable>(
    _ method: String, _ params: Fields = [:], env: LaunchEnvironment? = nil,
    requiring capabilities: Set<String> = []
  ) throws -> T {
    try rpcWithCapabilities(method, params, env: env, requiring: capabilities).0
  }
  private func rpcWithCapabilities<T: Decodable>(
    _ method: String, _ params: Fields, env: LaunchEnvironment?, requiring requested: Set<String>
  ) throws -> (T, Set<String>) {
    func invoke() throws -> (T, Set<String>) {
      let (socket, capabilities) = try connect()
      var requirements = requested
      if method.hasPrefix("terminal.") { requirements.insert("terminal") }
      else if method.hasPrefix("acp.") { requirements.insert("acp") }
      else if ["conversation.status", "conversation.read"].contains(method) {
        requirements.insert("attention")
      }
      else if method.hasPrefix("queue.") { requirements.insert("chatQueue") }
      if let required = requirements.subtracting(capabilities).first {
        throw LoomError("当前 loomd 不支持 \(required)。请先结束活动任务，再重启后台服务。")
      }
      return (try wireDecode(T.self, socket.call(method, params: params, environment: env)), capabilities)
    }
    do { return try invoke() } catch is LostConnection {
      if ["terminal.attach", "terminal.hook.set"].contains(method) {
        throw LoomError("后台连接中断，请重新连接并检查状态。")
      }
      if method == "agent.testModel" { throw LoomError("模型探测的结果未知，可手动重试。") }
      return try invoke()
    }
  }
}
