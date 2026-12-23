import CryptoKit
import Foundation

/// A Store is one host. A checked-out session has exactly one protocol reader/writer.
/// The SQLite turn lease still arbitrates other hosts.
final class RuntimeSession {
  var pipe: Transport?
  var nativeID: String?
  var lastRun: String?
  /// Project instructions the live Claude process was started with.
  var projectRules: String?
  /// Codex thread totals after the last usage update; nil when no baseline is known.
  var codexTotal: TurnUsage?
  /// Claude's running cost in this process after the last result; nil when unknown.
  var claudeCost: Double?
  fileprivate(set) var configurationChanged = false
  private let lock = NSLock()
  private var active: (Cancellation, TurnPermissions?)?
  func send(_ call: AgentCall) throws -> String {
    lock.withLock { active = (call.cancellation, call.permissions) }
    defer { lock.withLock { active = nil } }
    return try call.execute(session: self)
  }
  func interrupt(runID: String? = nil) {
    lock.withLock { if runID == nil || active?.1?.run == runID { active?.0.cancel() } }
  }
  // Steering (pi): messages typed while a turn runs join it before its next model request.
  private var steerOpen = false
  private var steerInbox = [String]()
  /// Accept steering for the turn that is about to run.
  func openSteering() { lock.withLock { steerOpen = true; steerInbox = [] } }
  func closeSteering() { lock.withLock { steerOpen = false; steerInbox = [] } }
  /// False once the turn stopped taking messages (finished, or not a steerable agent).
  func steer(_ text: String, runID: String) -> Bool {
    lock.withLock {
      guard steerOpen, active?.1?.run == runID, steerInbox.count < 32 else { return false }
      steerInbox.append(text)
      return true
    }
  }
  /// Messages waiting for the turn. With `closing`, an empty inbox also ends steering, so a
  /// message cannot slip in after the turn decided to finish.
  func takeSteering(closing: Bool) -> [String] {
    lock.withLock {
      let taken = steerInbox
      steerInbox = []
      if closing && taken.isEmpty { steerOpen = false }
      return taken
    }
  }
  func answerPermission(_ request: PermissionRequest, allow: Bool) -> PermissionAnswer {
    lock.withLock { active?.1?.answer(request, allow: allow) ?? .expired }
  }
  private var nextID = 10
  func rpcID() -> Int {
    defer { nextID += 1 }
    return nextID
  }
  func close() {
    pipe?.close()
    pipe = nil
    // A new process starts its own totals.
    codexTotal = nil
    claudeCost = nil
  }
  deinit { close() }
}

final class AgentRuntime {
  private struct Idle {
    let session: RuntimeSession
    let configuration: Data
    let ticket: UUID
    let since: TimeInterval
  }
  private let lock = NSLock()
  private var idle: [String: Idle] = [:]
  private var active = [String: RuntimeSession]()
  private let idleSeconds: TimeInterval
  init(idleSeconds: TimeInterval = 300) { self.idleSeconds = idleSeconds }

  func startOrResume(_ id: String, configuration: Data, previousRun: String?, native: String?)
    -> RuntimeSession
  {
    let old = lock.withLock { idle.removeValue(forKey: id) }
    let session: RuntimeSession
    if let old, old.configuration == configuration, let native,
      old.session.nativeID == native, old.session.lastRun == previousRun,
      old.session.pipe?.isAlive == true
    {
      old.session.pipe?.resetBudget()
      session = old.session
    } else {
      old?.session.close()
      session = RuntimeSession()
      session.configurationChanged = old.map { $0.configuration != configuration } ?? false
    }
    lock.withLock { active[id] = session }
    return session
  }
  func end(_ id: String) { _ = lock.withLock { active.removeValue(forKey: id) } }
  func session(_ id: String) -> RuntimeSession? {
    lock.withLock { active[id] }
  }

  func park(_ session: RuntimeSession, id: String, configuration: Data, run: String) {
    let ticket = UUID()
    session.lastRun = run
    session.configurationChanged = false
    let evicted: Idle? = lock.withLock {
      let old = idle.updateValue(
        Idle(
          session: session, configuration: configuration, ticket: ticket,
          since: ProcessInfo.processInfo.systemUptime), forKey: id)
      if idle.count > 12, let oldest = idle.min(by: { $0.value.since < $1.value.since })?.key {
        return idle.removeValue(forKey: oldest)
      }
      return old
    }
    evicted?.session.close()
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + idleSeconds) { [weak self] in
      guard let self else { return }
      let expired: Idle? = self.lock.withLock {
        guard self.idle[id]?.ticket == ticket else { return nil }
        return self.idle.removeValue(forKey: id)
      }
      expired?.session.close()
    }
  }
}

struct RuntimeConfiguration {
  let live: Data
  let binding: String
  init(
    conversation: Conversation, directory: URL, executable: URL, snapshot: LaunchEnvironment,
    access: AccessMode, acp: ACPLauncher? = nil
  ) throws {
    let env = try snapshot.child(conversation.agent, executable: executable, cwd: directory)
    var identity = [
      "agent": conversation.agent.rawValue, "cwd": directory.path,
      "binary": executable.resolvingSymlinksInPath().path,
      "model": conversation.model ?? "", "access": access.binding,
      "origin": snapshot.source == "terminal" ? "terminal" : "user",
    ]
    if let acp {
      identity["acp"] = try String(decoding: JSONEncoder().encode(acp.arguments), as: UTF8.self)
      identity["launcher"] = acp.command
    }
    if let attributes = try? FileManager.default.attributesOfItem(
      atPath: executable.resolvingSymlinksInPath().path)
    {
      identity["inode"] = (attributes[.systemFileNumber] as? NSNumber)?.stringValue
      identity["mtime"] = (attributes[.modificationDate] as? Date).map {
        String($0.timeIntervalSince1970)
      }
    }
    for key in [
      "HOME", "CODEX_HOME", "CLAUDE_CONFIG_DIR", "XDG_CONFIG_HOME", "OPENCODE_CONFIG",
      "OPENCODE_CONFIG_DIR",
    ] {
      identity[key] = env[key]
    }
    for key in ["ANTHROPIC_BASE_URL", "OPENAI_BASE_URL"] {
      if let raw = env[key], var url = URLComponents(string: raw) {
        url.user = nil
        url.password = nil
        url.query = nil
        url.fragment = nil
        identity[key] = url.string
      }
    }
    let home = env["HOME"] ?? NSHomeDirectory()
    let xdg = env["XDG_CONFIG_HOME"] ?? home + "/.config"
    let paths: [String]
    switch conversation.agent {
    case .codex: paths = [(env["CODEX_HOME"] ?? home + "/.codex") + "/config.toml"]
    case .claude: paths = [(env["CLAUDE_CONFIG_DIR"] ?? home + "/.claude") + "/settings.json"]
    case .acp, .loom: paths = []
    case .opencode:
      paths = [
        env["OPENCODE_CONFIG"] ?? xdg + "/opencode/opencode.json", xdg + "/opencode/opencode.jsonc",
      ]
    }
    for path in paths {
      if let date = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate]
        as? Date
      {
        identity[path] = String(date.timeIntervalSince1970)
      }
    }
    let publicBytes = try JSONSerialization.data(withJSONObject: identity, options: .sortedKeys)
    binding = "p1:" + Data(SHA256.hash(data: publicBytes)).base64EncodedString() + ":"
    // Credential changes invalidate the live process. This digest stays in the pool only.
    let privateBytes = try JSONSerialization.data(withJSONObject: env, options: .sortedKeys)
    live = Data(SHA256.hash(data: publicBytes + privateBytes))
  }
}

extension Store {
  public func interruptSession(_ id: String, runID: String? = nil) {
    runtime.session(id)?.interrupt(runID: runID)
  }
  /// Deliver a steering message to a running Loom Agent turn.
  public func steer(run: String, text: String) throws -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.utf8.count <= 16_384, !trimmed.contains("\0") else {
      throw LoomError("Invalid steering message")
    }
    guard let conversation = try rows("SELECT conversation FROM turns WHERE id=? AND status='running'", [run])
      .first?[0]
    else { return false }
    return runtime.session(conversation)?.steer(trimmed, runID: run) ?? false
  }
  @discardableResult public func answerPermission(_ request: PermissionRequest, allow: Bool)
    -> PermissionAnswer
  {
    runtime.session(request.conversation)?.answerPermission(request, allow: allow) ?? .expired
  }
}
