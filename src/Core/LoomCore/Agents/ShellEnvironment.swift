import Darwin
import Foundation
import LoomSystem

/// In-memory only. The default capture starts with account identity, not the
/// credentials or configuration directories of the GUI that launched Loom.
public struct LaunchEnvironment: Codable, Equatable, Sendable {
  public let source: String
  public let capturedAt: Date
  public let warning: String?
  let values: [String: String]
  /// The captured PATH, for hints such as whether ~/.local/bin is reachable.
  public var path: String? { values["PATH"] }

  static let general: Set<String> = [
    "HOME", "USER", "LOGNAME", "SHELL", "LANG", "LC_ALL", "LC_CTYPE", "LC_MESSAGES", "PATH",
    "TMPDIR",
    "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "SSH_AUTH_SOCK",
    "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy",
    "no_proxy",
    "SSL_CERT_FILE", "SSL_CERT_DIR", "NODE_EXTRA_CA_CERTS", "REQUESTS_CA_BUNDLE", "CURL_CA_BUNDLE",
  ]
  static let claudeKeys: Set<String> = [
    "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL", "CLAUDE_CODE_OAUTH_TOKEN",
    "CLAUDE_CONFIG_DIR", "ANTHROPIC_MODEL", "ANTHROPIC_DEFAULT_OPUS_MODEL",
    "ANTHROPIC_DEFAULT_SONNET_MODEL",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL", "ANTHROPIC_SMALL_FAST_MODEL",
  ]
  static let openAI: Set<String> = [
    "OPENAI_API_KEY", "OPENAI_BASE_URL", "CODEX_HOME", "CODEX_API_KEY",
  ]
  static let openCodeKeys: Set<String> = [
    "OPENCODE_CONFIG", "OPENCODE_CONFIG_DIR", "OPENCODE_API_KEY",
  ]
  static let providerKeys = claudeKeys.union(openAI).union(openCodeKeys)
  static let allKeys = general.union(providerKeys)
  static let parent = ProcessInfo.processInfo.environment
  static let fixtureKeys = [
    "LOOM_TEST_CHILD", "LOOM_TEST_CODEX_TRACE", "LOOM_TEST_CODEX_CASE", "LOOM_TEST_UNSAFE_PROFILE",
  ]
  func launcherOverride(_ agent: Agent) -> String? {
    let key = "LOOM_" + agent.rawValue.uppercased() + "_PATH"
    return values[key] ?? Self.parent[key]
  }
  // Explicit per-invocation launchers continue to work with an already running
  // daemon. Only the isolated test profile forwards protocol-fixture controls.
  var forDaemon: Self {
    var fields = values
    for agent in Agent.builtIns {
      let key = "LOOM_" + agent.rawValue.uppercased() + "_PATH"
      fields[key] = Self.parent[key]
    }
    if Self.parent["LOOM_DATA_DIR"] != nil {
      for key in Self.fixtureKeys { fields[key] = Self.parent[key] }
    }
    return Self(source: source, capturedAt: capturedAt, warning: warning, values: fields)
  }
  static var account: (home: String, user: String, shell: String) {
    var pw = passwd()
    var result: UnsafeMutablePointer<passwd>?
    var buffer = [CChar](repeating: 0, count: 16384)
    return buffer.withUnsafeMutableBufferPointer {
      if getpwuid_r(getuid(), &pw, $0.baseAddress, $0.count, &result) == 0, result != nil {
        return (
          String(cString: pw.pw_dir), String(cString: pw.pw_name), String(cString: pw.pw_shell)
        )
      }
      return (NSHomeDirectory(), NSUserName(), "/bin/zsh")
    }
  }
  static var seed: [String: String] {
    let account = account
    return [
      "HOME": account.home, "USER": account.user, "LOGNAME": account.user, "SHELL": account.shell,
      "TMPDIR": FileManager.default.temporaryDirectory.path,
      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
      "LANG": parent["LANG"] ?? "en_US.UTF-8",
    ]
  }
  static let fast = LaunchEnvironment(
    source: "fallback", capturedAt: Date(), warning: nil, values: seed)
  static func terminal(_ env: [String: String]) -> Self {
    .init(
      source: "terminal", capturedAt: Date(), warning: nil,
      values: seed.merging(env.filter { allKeys.contains($0.key) }) { _, v in v })
  }
  func child(_ agent: Agent, executable: URL, cwd: URL, login: Bool = false) throws -> [String:
    String]
  {
    let keys: Set<String>
    switch agent {
    case .acp, .loom: keys = []  // Use the registered program’s own login and normal config directories.
    case .codex: keys = Self.openAI
    case .claude: keys = Self.claudeKeys
    case .opencode:
      keys = Self.openCodeKeys.union([
        "ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL", "OPENAI_API_KEY", "OPENAI_BASE_URL",
      ])
    }
    var env = values.filter { Self.general.contains($0.key) || keys.contains($0.key) }
    env["PATH"] = ([executable.deletingLastPathComponent().path] + searchDirectories).joined(
      separator: ":")
    env["PWD"] = cwd.path
    if agent == .claude && !login {
      try applyClaudeProvider(to: &env)
      if env["ANTHROPIC_BASE_URL"] != nil
        && ["ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_API_KEY"].allSatisfy({ env[$0]?.isEmpty != false })
      {
        throw LoomError("Claude 自定义网关缺少同一配置来源的凭据。请检查 Claude 的用户配置。")
      }
    }
    if agent == .codex, !login, env["OPENAI_BASE_URL"] != nil,
      ["OPENAI_API_KEY", "CODEX_API_KEY"].allSatisfy({ env[$0]?.isEmpty != false })
    {
      throw LoomError("Codex 自定义端点缺少同一配置来源的凭据。请检查 Codex 的用户配置。")
    }
    if agent == .opencode {
      for (url, key) in [
        ("ANTHROPIC_BASE_URL", "ANTHROPIC_API_KEY"), ("OPENAI_BASE_URL", "OPENAI_API_KEY"),
      ]
      where env[key]?.isEmpty != false { env.removeValue(forKey: url) }
    }
    // Test controls apply only to an explicitly overridden protocol fixture in an isolated profile.
    if Self.parent["LOOM_DATA_DIR"] != nil
      && launcherOverride(agent) == executable.path
    {
      for key in Self.fixtureKeys { env[key] = values[key] ?? Self.parent[key] }
    }
    return env
  }
  var searchDirectories: [String] {
    let home = values["HOME"] ?? NSHomeDirectory()
    let known =
      [
        "/.local/bin", "/.npm-global/bin", "/.opencode/bin", "/.bun/bin", "/.volta/bin",
        "/.asdf/shims", "/.local/share/mise/shims",
      ].map { home + $0 } + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
    var seen = Set<String>()
    return
      ((values["PATH"] ?? "").components(separatedBy: ":") + known).filter {
        $0.hasPrefix("/") && seen.insert($0).inserted
      }
  }

  /// Invoked only in a child of the login shell. Emit selected fields without
  /// quoting or interpreting them; frame markers let the parent ignore banners.
  static func dumpIfRequested() {
    let args = CommandLine.arguments
    guard args.count == 2, args[1] == "--loom-capture-environment",
      let marker = parent["LOOM_CAPTURE_MARKER"], UUID(uuidString: marker) != nil
    else { return }
    var fields = ["", marker]
    for key in allKeys.sorted() { if let v = parent[key] { fields.append(key + "=" + v) } }
    fields += [marker, ""]
    FileHandle.standardOutput.write(Data(fields.joined(separator: "\0").utf8))
    exit(0)
  }
}

public actor ShellEnvironment {
  public static let shared = ShellEnvironment()
  private var cached: LaunchEnvironment?
  private var fileDates: [String: Date] = [:]
  private func configurationDates(_ snapshot: LaunchEnvironment) -> [String: Date] {
    let v = snapshot.values
    let home = LaunchEnvironment.account.home
    let xdg = v["XDG_CONFIG_HOME"] ?? home + "/.config"
    let files = [
      home + "/.zshenv", home + "/.zprofile", home + "/.zshrc", home + "/.bash_profile",
      home + "/.profile",
      home + "/.bashrc", xdg + "/fish/config.fish",
      (v["CODEX_HOME"] ?? home + "/.codex") + "/config.toml",
      (v["CLAUDE_CONFIG_DIR"] ?? home + "/.claude") + "/settings.json",
      v["OPENCODE_CONFIG"] ?? xdg + "/opencode/opencode.json", xdg + "/opencode/opencode.jsonc",
    ]
    var dates = [String: Date]()
    for path in files {
      dates[path] =
        (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate]) as? Date
    }
    return dates
  }
  public func snapshot(refresh: Bool = false, terminal: Bool = false) -> LaunchEnvironment {
    if terminal { return .terminal(LaunchEnvironment.parent) }
    if !refresh, let cached,
      Date().timeIntervalSince(cached.capturedAt) < (cached.warning == nil ? 300 : 30),
      configurationDates(cached) == fileDates
    {
      return cached
    }
    let seed = LaunchEnvironment.seed
    let helper = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
    let result = Self.capture(
      shell: seed["SHELL"]!, seed: seed, helper: helper, forceInteractive: refresh)
    fileDates = configurationDates(result)
    cached = result
    return result
  }

  static func capture(
    shell: String, seed: [String: String], helper: URL, budget: TimeInterval = 5,
    forceInteractive: Bool = false
  )
    -> LaunchEnvironment
  {
    let start = ProcessInfo.processInfo.systemUptime
    let marker = UUID().uuidString
    let script = #"exec "$LOOM_CAPTURE_EXE" --loom-capture-environment"#
    var input = seed
    input["LOOM_CAPTURE_EXE"] = helper.path
    input["LOOM_CAPTURE_MARKER"] = marker
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var warning = "登录环境不可用，已使用本机备用环境。"
    func snapshot(_ source: String, _ values: [String: String], _ note: String?)
      -> LaunchEnvironment
    {
      .init(source: source, capturedAt: Date(), warning: note, values: values)
    }
    do {
      try FileManager.default.createDirectory(
        at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    } catch { return snapshot("fallback", seed, warning) }
    defer { try? FileManager.default.removeItem(at: dir) }
    var best: LaunchEnvironment?
    for interactive in [false, true] {
      let remaining = budget - (ProcessInfo.processInfo.systemUptime - start)
      guard remaining > 0 else { break }
      let shellName = URL(fileURLWithPath: shell).lastPathComponent
      guard ["bash", "zsh", "sh", "fish", "ksh"].contains(shellName) else { break }
      var args = [shell]
      if interactive { args.append("-i") }
      args += ["-l", "-c", script]
      let argv = args.map { strdup($0) } + [nil]
      let envp = input.map { strdup($0.key + "=" + $0.value) } + [nil]
      defer {
        argv.forEach { free($0) }
        envp.forEach { free($0) }
      }
      var bytes = [CChar](repeating: 0, count: 256 * 1024)
      let count = loom_capture_shell(
        shell, argv, envp, dir.path, &bytes, Int32(bytes.count), Int32(remaining * 1000))
      guard count > 0 else {
        if count == -2 { warning = "登录 shell 超时，已使用可用的发现结果。" }
        if count == -1 && !interactive { continue }
        break
      }
      let fields = Data(bytes: bytes, count: Int(count)).split(
        separator: 0, omittingEmptySubsequences: false)
      let token = Data(marker.utf8)
      guard let first = fields.firstIndex(of: token), let last = fields.lastIndex(of: token),
        last > first
      else { continue }
      var values = seed
      for field in fields[(first + 1)..<last] {
        guard let s = String(data: field, encoding: .utf8), let split = s.firstIndex(of: "=") else {
          continue
        }
        let key = String(s[..<split])
        if LaunchEnvironment.allKeys.contains(key) {
          values[key] = String(s[s.index(after: split)...])
        }
      }
      let resolved = snapshot(interactive ? "interactive-login" : "login-shell", values, nil)
      // Only probe interactive startup files if an installed command could still be missing.
      if !interactive {
        best = resolved
        if forceInteractive
          || Agent.builtIns.contains(where: { $0.locate(path: nil, environment: resolved) == nil })
        {
          continue
        }
      }
      return resolved
    }
    return best.map { snapshot($0.source, $0.values, warning) }
      ?? snapshot("fallback", seed, warning)
  }
}
