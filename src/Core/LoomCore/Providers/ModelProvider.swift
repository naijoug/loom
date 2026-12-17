import Foundation

/// Model providers for the built-in Loom Agent: an API endpoint, its wire protocol and its key.
/// Settings live in SQLite (`model_providers`); keys live only in `provider-keys.json` (0600)
/// in the profile directory and never cross the wire back to clients.

public struct ModelProvider: Codable, Identifiable, Equatable, Sendable {
  /// Wire protocol of the endpoint.
  public enum API: String, Codable, CaseIterable, Sendable {
    /// OpenAI Chat Completions: OpenAI, DeepSeek, Gemini (OpenAI-compatible endpoint),
    /// OpenRouter, Ollama and most local relays.
    case openai
    /// Anthropic Messages: Anthropic and Anthropic-compatible relays.
    case anthropic

    public var label: String {
      switch self {
      case .openai: "OpenAI Chat Completions"
      case .anthropic: "Anthropic Messages"
      }
    }
  }

  public let id: String
  public var name: String
  public var api: API
  /// OpenAI: includes `/v1` (requests go to `<base>/chat/completions`).
  /// Anthropic: without `/v1` (requests go to `<base>/v1/messages`).
  public var baseURL: String
  /// Environment variable that holds the key; a saved key takes precedence.
  public var keyEnv: String?
  /// Models offered in pickers. Empty means "ask the endpoint".
  public var models: [String]
  public var defaultModel: String?
  /// Tokens the models accept; compaction starts 16k below it. nil means 128k.
  public var contextWindow: Int?
  public static let defaultContextWindow = 128_000
  /// Whether a key is saved for this provider. Filled in by the host, ignored on save.
  public var hasKey: Bool

  public init(
    id: String, name: String, api: API, baseURL: String, keyEnv: String? = nil,
    models: [String] = [], defaultModel: String? = nil, contextWindow: Int? = nil,
    hasKey: Bool = false
  ) {
    self.contextWindow = contextWindow
    self.id = id
    self.name = name
    self.api = api
    self.baseURL = baseURL
    self.keyEnv = keyEnv
    self.models = models
    self.defaultModel = defaultModel
    self.hasKey = hasKey
  }

  /// Endpoints on this machine or the private network may run without a key.
  public var isLocal: Bool {
    guard let host = URL(string: baseURL)?.host?.lowercased() else { return false }
    return Self.isPrivate(host: host)
  }

  static func isPrivate(host: String) -> Bool {
    let clean = host.lowercased()
    if ["localhost", "::1", "[::1]"].contains(clean) || clean.hasSuffix(".local")
      || clean.hasSuffix(".localhost")
    {
      return true
    }
    let rawParts = clean.split(separator: ".", omittingEmptySubsequences: false)
    if rawParts.count == 4,
       let a = Int(rawParts[0]), let b = Int(rawParts[1]),
       let c = Int(rawParts[2]), let d = Int(rawParts[3]),
       [a, b, c, d].allSatisfy({ (0...255).contains($0) })
    {
      return a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && (16...31).contains(b))
    }
    return false
  }

  /// Ready-made settings for common services; the user can still edit every field.
  public struct Preset: Identifiable, Sendable {
    public let id, name: String
    public let api: API
    public let baseURL: String
    public let keyEnv: String?
    public let defaultModel: String?
    public let needsKey: Bool
    public let note: String
  }

  public static let presets: [Preset] = [
    Preset(
      id: "deepseek", name: "DeepSeek", api: .openai, baseURL: "https://api.deepseek.com/v1",
      keyEnv: "DEEPSEEK_API_KEY", defaultModel: "deepseek-chat", needsKey: true,
      note: "DeepSeek 开放平台 API Key"),
    Preset(
      id: "openai", name: "OpenAI", api: .openai, baseURL: "https://api.openai.com/v1",
      keyEnv: "OPENAI_API_KEY", defaultModel: nil, needsKey: true, note: "OpenAI API Key"),
    Preset(
      id: "gemini", name: "Gemini", api: .openai,
      baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
      keyEnv: "GEMINI_API_KEY", defaultModel: nil, needsKey: true,
      note: "Google AI Studio API Key，走 Gemini 的 OpenAI 兼容端点"),
    Preset(
      id: "anthropic", name: "Anthropic", api: .anthropic, baseURL: "https://api.anthropic.com",
      keyEnv: "ANTHROPIC_API_KEY", defaultModel: nil, needsKey: true, note: "Anthropic API Key"),
    Preset(
      id: "openrouter", name: "OpenRouter", api: .openai, baseURL: "https://openrouter.ai/api/v1",
      keyEnv: "OPENROUTER_API_KEY", defaultModel: nil, needsKey: true, note: "OpenRouter API Key"),
    Preset(
      id: "local", name: "本机中转", api: .openai, baseURL: "http://127.0.0.1:3425/v1",
      keyEnv: nil, defaultModel: nil, needsKey: false,
      note: "本机运行的 OpenAI 兼容中转（如 Magpie、CLIProxyAPI、LiteLLM），改成它监听的端口"),
    Preset(
      id: "ollama", name: "Ollama", api: .openai, baseURL: "http://127.0.0.1:11434/v1",
      keyEnv: nil, defaultModel: nil, needsKey: false, note: "本机 Ollama"),
  ]

  /// Rejects identifiers, URLs and names that could escape their field or leak credentials.
  func validated() throws -> ModelProvider {
    var p = self
    p.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    p.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    while p.baseURL.hasSuffix("/") { p.baseURL.removeLast() }
    guard id.range(of: #"^[a-z0-9][a-z0-9-]{0,31}\z"#, options: .regularExpression) != nil else {
      throw LoomError("服务商 ID 只能用小写字母、数字和连字符（最多 32 个字符）。")
    }
    guard !p.name.isEmpty, p.name.count <= 64,
      p.name.rangeOfCharacter(from: .controlCharacters) == nil
    else { throw LoomError("请填写服务商名称（最多 64 个字符）。") }
    guard let url = URLComponents(string: p.baseURL), let scheme = url.scheme?.lowercased(),
      let host = url.host?.lowercased(), !host.isEmpty, url.user == nil, url.password == nil,
      url.query == nil, url.fragment == nil, p.baseURL.utf8.count <= 512
    else { throw LoomError("Base URL 需要是不带账号、查询串的 http(s) 地址。") }
    guard scheme == "https" || (scheme == "http" && Self.isPrivate(host: host)) else {
      throw LoomError("明文 http 只允许本机或内网地址，公网服务请用 https。")
    }
    if let env = keyEnv?.trimmingCharacters(in: .whitespaces), !env.isEmpty {
      guard env.range(of: #"^[A-Z_][A-Z0-9_]{0,63}\z"#, options: .regularExpression) != nil else {
        throw LoomError("环境变量名只能用大写字母、数字和下划线。")
      }
      p.keyEnv = env
    } else {
      p.keyEnv = nil
    }
    p.models = Array(
      NSOrderedSet(
        array: models.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
          !$0.isEmpty
        }
      ).array as! [String]
    )
    guard p.models.count <= 200 else { throw LoomError("模型列表最多 200 项。") }
    if let model = defaultModel?.trimmingCharacters(in: .whitespacesAndNewlines), !model.isEmpty {
      p.defaultModel = model
    } else {
      p.defaultModel = nil
    }
    for model in p.models + [p.defaultModel].compactMap({ $0 }) {
      guard model.utf8.count <= 128, model.first != "-",
        model.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil
      else { throw LoomError("模型名不能包含空白，也不能以 - 开头：" + model.prefix(40)) }
    }
    if let window = contextWindow {
      guard (8_192...4_000_000).contains(window) else {
        throw LoomError("上下文窗口应在 8192 到 4000000 token 之间。")
      }
    }
    p.hasKey = false
    return p
  }
}

/// A Loom Agent model reference: `<provider id>/<model>`. Provider IDs never contain `/`,
/// so model names may (OpenRouter and relays use `vendor/model`).
public struct ProviderModel: Equatable, Sendable {
  public let provider: String
  public let model: String
  public init(provider: String, model: String) {
    self.provider = provider
    self.model = model
  }
  public init?(_ value: String) {
    guard let slash = value.firstIndex(of: "/") else { return nil }
    provider = String(value[..<slash])
    model = String(value[value.index(after: slash)...])
    guard !provider.isEmpty, !model.isEmpty else { return nil }
  }
  public var value: String { provider + "/" + model }
}

extension Store {
  static let providerSchema =
    "CREATE TABLE IF NOT EXISTS model_providers(id TEXT PRIMARY KEY, body TEXT NOT NULL, position INTEGER NOT NULL)"

  var providerKeysURL: URL { root.appendingPathComponent("provider-keys.json") }

  func providerKeys() -> [String: String] {
    guard let data = try? Data(contentsOf: providerKeysURL),
      let keys = try? JSONDecoder().decode([String: String].self, from: data)
    else { return [:] }
    return keys
  }

  private func writeProviderKeys(_ keys: [String: String]) throws {
    let data = try JSONEncoder().encode(keys)
    let tmp = root.appendingPathComponent(".provider-keys-\(UUID().uuidString)")
    guard
      FileManager.default.createFile(
        atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600])
    else { throw LoomError("无法保存服务商密钥。") }
    _ = try FileManager.default.replaceItemAt(providerKeysURL, withItemAt: tmp)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o600], ofItemAtPath: providerKeysURL.path)
  }

  public func providers() throws -> [ModelProvider] {
    let keys = providerKeys()
    return try rows("SELECT body FROM model_providers ORDER BY position, id").compactMap {
      guard let body = $0[0] else { return nil }
      var p = try JSONDecoder().decode(ModelProvider.self, from: Data(body.utf8))
      p.hasKey = keys[p.id]?.isEmpty == false
      return p
    }
  }

  public func provider(_ id: String) throws -> ModelProvider {
    guard let p = try providers().first(where: { $0.id == id }) else {
      throw LoomError("没有找到服务商 \(id)。请在 Agent 设置中添加。")
    }
    return p
  }

  /// `key` nil keeps the saved key, empty clears it.
  public func saveProvider(_ provider: ModelProvider, key: String?) throws {
    let p = try provider.validated()
    if let key {
      guard key.utf8.count <= 4096, key.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
      else { throw LoomError("API Key 不能包含空白或换行。") }
    }
    let body = String(decoding: try JSONEncoder().encode(p), as: UTF8.self)
    try transaction {
      try rows(
        """
        INSERT INTO model_providers(id,body,position)
        VALUES(?,?,(SELECT COALESCE(MAX(position),0)+1 FROM model_providers))
        ON CONFLICT(id) DO UPDATE SET body=excluded.body
        """, [p.id, body])
      if let key {
        var keys = providerKeys()
        keys[p.id] = key.isEmpty ? nil : key
        try writeProviderKeys(keys)
      }
    }
  }

  public func deleteProvider(_ id: String) throws {
    try transaction {
      try rows("DELETE FROM model_providers WHERE id=?", [id])
      var keys = providerKeys()
      if keys.removeValue(forKey: id) != nil { try writeProviderKeys(keys) }
    }
  }

  /// Saved key first, then the named environment variable from the login shell or loomd.
  func credential(for p: ModelProvider, environment: LaunchEnvironment) -> String? {
    if let key = providerKeys()[p.id], !key.isEmpty { return key }
    guard let name = p.keyEnv else { return nil }
    let value = environment.values[name] ?? LaunchEnvironment.parent[name]
    return value?.isEmpty == false ? value : nil
  }

  /// Every `<provider>/<model>` the Loom Agent can use, provider order first.
  public func loomModels(fetch: Bool = false) throws -> [String] {
    var result = [String]()
    for p in try providers() {
      // The default model leads its provider's group.
      var names = [p.defaultModel].compactMap { $0 } + p.models.filter { $0 != p.defaultModel }
      if names.isEmpty || fetch {
        let remote = modelInfo(p, refresh: true)
        names += remote.map(\.id).filter { !names.contains($0) }
      }
      result += names.map { ProviderModel(provider: p.id, model: $0).value }
    }
    return result
  }

  /// Models a provider reports with their windows, cached per loomd process. A failed or slow
  /// listing is cached as empty so turns never wait on it twice.
  func modelInfo(_ p: ModelProvider, refresh: Bool = false, timeout: TimeInterval = 10)
    -> [(id: String, window: Int?)]
  {
    let key = p.id + "\u{0}" + p.baseURL
    if !refresh, let cached = modelWindows.get(key) { return cached }
    let info = (try? ModelClient(provider: p, key: credential(for: p, environment: environment))
      .listModelInfo(timeout: timeout)) ?? []
    modelWindows.set(key, info)
    return info
  }

  /// The window compaction works against: the provider setting, else what the endpoint reports
  /// for this model, else 128k.
  func contextWindow(_ p: ModelProvider, model: String) -> Int {
    if let window = p.contextWindow { return window }
    return modelInfo(p, timeout: 3).first { $0.id == model }?.window ?? ModelProvider.defaultContextWindow
  }

  func loomAgentSetup(
    model: String?, agentDefault: String?, environment: LaunchEnvironment, project: URL? = nil
  ) throws -> LoomAgentSetup {
    let (p, name) = try resolveLoomModel(model, agentDefault: agentDefault)
    return LoomAgentSetup(
      provider: p, model: name, key: credential(for: p, environment: environment),
      sessions: root.appendingPathComponent("loom-agent"),
      contextWindow: contextWindow(p, model: name),
      skills: LoomResources.discover(.skill, profile: root, project: project),
      prompts: LoomResources.discover(.prompt, profile: root, project: project))
  }

  /// Resolve the model a Loom Agent turn uses: the conversation's, the agent default, or the
  /// first provider's default.
  func resolveLoomModel(_ requested: String?, agentDefault: String?) throws -> (
    ModelProvider, String
  ) {
    let all = try providers()
    guard !all.isEmpty else { throw LoomError("Loom Agent 需要先在 Agent 设置里添加一个模型服务商。") }
    for value in [requested, agentDefault].compactMap({ $0 }) {
      guard let ref = ProviderModel(value) else {
        throw LoomError("Loom Agent 的模型要写成「服务商/模型」，例如 deepseek/deepseek-chat。")
      }
      guard let p = all.first(where: { $0.id == ref.provider }) else {
        throw LoomError("没有找到服务商 \(ref.provider)。")
      }
      return (p, ref.model)
    }
    for p in all {
      if let model = p.defaultModel ?? p.models.first { return (p, model) }
    }
    throw LoomError("请为服务商 \(all[0].name) 设置默认模型，或在输入框下方选择模型。")
  }
}

/// Per-process cache of provider model listings.
final class ModelWindowCache: @unchecked Sendable {
  private let lock = NSLock()
  private var entries = [String: [(id: String, window: Int?)]]()
  func get(_ key: String) -> [(id: String, window: Int?)]? { lock.withLock { entries[key] } }
  func set(_ key: String, _ value: [(id: String, window: Int?)]) { lock.withLock { entries[key] = value } }
}
