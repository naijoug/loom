import Foundation

/// Provider checks run by loomd, and the DaemonClient calls behind Settings and `loom provider`.

extension Store {
  /// A minimal streamed request without tools. Returns the model name the endpoint reported.
  public func testProvider(_ id: String, model: String?, environment: LaunchEnvironment? = nil)
    throws -> String
  {
    let p = try provider(id)
    let env = environment ?? self.environment
    guard let name = model ?? p.defaultModel ?? p.models.first else {
      throw LoomError("请先为 \(p.name) 填写默认模型或模型列表。")
    }
    var client = ModelClient(provider: p, key: credential(for: p, environment: env))
    client.maxTokens = 64
    let deadline = ProcessInfo.processInfo.systemUptime + 45
    var text = ""
    let reply = try client.stream(
      model: name, system: "You are a connection check.",
      messages: [LoomMessage(role: .user, text: "Reply only with OK.")], tools: [],
      onText: { text += $0 },
      poll: {
        if ProcessInfo.processInfo.systemUptime > deadline { throw LoomError("测试超时（45 秒）") }
      })
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LoomError("模型没有返回文字")
    }
    return reply.model ?? name
  }

  public func remoteModels(_ id: String, environment: LaunchEnvironment? = nil) throws -> [String] {
    let p = try provider(id)
    return try ModelClient(provider: p, key: credential(for: p, environment: environment ?? self.environment))
      .listModels()
  }

  /// `agent.doctor` for the Loom Agent: no program to probe, only providers and keys.
  func loomDiagnostics(environment: LaunchEnvironment) throws -> [String: String] {
    let all = try providers()
    var report = [
      "agent": "loom", "environment": environment.source, "pathSource": "built-in",
      "discovery": all.isEmpty ? "missing" : "installed", "toolApproval": "host",
      "sessionLifecycle": "reusable", "modelAccess": "untested",
      "providers": all.map(\.id).joined(separator: ","),
    ]
    let ready = all.filter { $0.isLocal || credential(for: $0, environment: environment) != nil }
    if all.isEmpty {
      report["protocol"] = "missing"
      report["error"] = "还没有模型服务商"
    } else if ready.isEmpty {
      report["protocol"] = "missing"
      report["error"] = "服务商都缺少 API Key"
    } else {
      report["protocol"] = "ready"
      report["executable"] = "loomd (built-in)"
      report["authentication"] = ready.count == all.count ? "logged-in" : "partial"
    }
    return report
  }
}

extension DaemonClient {
  public func providers() throws -> [ModelProvider] {
    let value: [ModelProvider] = try rpc("provider.list", requiring: ["providers"])
    return value
  }
  /// `key` nil keeps the saved key; an empty string removes it.
  public func saveProvider(_ provider: ModelProvider, key: String?) throws {
    var p = [
      "provider": String(decoding: try JSONEncoder().encode(provider), as: UTF8.self),
      "request": UUID().uuidString,
    ]
    p["key"] = key
    let _: Bool = try rpc("provider.save", p, requiring: ["providers"])
  }
  public func deleteProvider(_ id: String) throws {
    let _: Bool = try rpc(
      "provider.delete", ["id": id, "request": UUID().uuidString], requiring: ["providers"])
  }
  public func testProvider(_ id: String, model: String? = nil) throws -> String {
    var p = ["id": id]
    p["model"] = model
    return try rpc("provider.test", p, env: environment, requiring: ["providers"])
  }
  public func remoteModels(_ id: String) throws -> [String] {
    try rpc("provider.models", ["id": id], env: environment, requiring: ["providers"])
  }
}
