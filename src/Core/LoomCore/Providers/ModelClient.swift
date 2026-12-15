import Foundation

/// One provider endpoint: builds OpenAI Chat Completions or Anthropic Messages requests from
/// neutral `LoomMessage`s and folds their server-sent events back into a `ModelReply`.
struct ModelClient {
  let provider: ModelProvider
  let key: String?
  var maxTokens = 16_384

  init(provider: ModelProvider, key: String?) {
    self.provider = provider
    self.key = key
  }

  private func endpoint(_ path: String) throws -> URL {
    let prefix = provider.api == .anthropic ? "/v1" : ""
    guard let url = URL(string: provider.baseURL + prefix + path) else {
      throw LoomError("服务商地址无效")
    }
    return url
  }

  private func request(_ path: String, body: JSON?) throws -> URLRequest {
    if key == nil && !provider.isLocal {
      throw LoomError("服务商 \(provider.name) 缺少 API Key。请在 Agent 设置中填写。")
    }
    var r = URLRequest(url: try endpoint(path))
    r.httpMethod = body == nil ? "GET" : "POST"
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    r.setValue("loom/\(LoomVersion.current)", forHTTPHeaderField: "User-Agent")
    switch provider.api {
    case .openai:
      if let key { r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
    case .anthropic:
      if let key { r.setValue(key, forHTTPHeaderField: "x-api-key") }
      r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
    }
    if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body) }
    return r
  }

  // MARK: Model list

  func listModels(timeout: TimeInterval = 10) throws -> [String] {
    try listModelInfo(timeout: timeout).map(\.id)
  }

  /// Model IDs with the context window the endpoint reports, when it does (OpenAI-compatible
  /// relays and OpenRouter: `context_length`; Anthropic: `max_input_tokens`; Gemini:
  /// `inputTokenLimit`).
  func listModelInfo(timeout: TimeInterval = 10) throws -> [(id: String, window: Int?)] {
    let stream = ModelStream(try request("/models", body: nil))
    defer { stream.cancel() }
    let deadline = ProcessInfo.processInfo.systemUptime + timeout
    let data = try stream.body {
      if ProcessInfo.processInfo.systemUptime > deadline { throw LoomError("获取模型列表超时") }
    }
    try check(stream.status, data)
    guard let obj = try? JSONSerialization.jsonObject(with: data) as? JSON,
      let list = (obj["data"] ?? obj["models"]) as? [JSON]
    else { throw LoomError("服务商没有返回可识别的模型列表") }
    return list.compactMap { item -> (id: String, window: Int?)? in
      guard var id = (item["id"] ?? item["name"]) as? String else { return nil }
      if id.hasPrefix("models/") { id = String(id.dropFirst(7)) }
      guard id.utf8.count <= 128, id.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
        return nil
      }
      let keys = ["context_length", "context_window", "max_input_tokens", "inputTokenLimit", "max_context_length"]
      let window = keys.lazy.compactMap { (item[$0] as? NSNumber)?.intValue }.first { $0 >= 1024 }
      return (id, window)
    }
  }

  /// Short, fixed explanation for an HTTP failure. The upstream message is kept only when it is
  /// short and never contains the key.
  func check(_ status: Int?, _ body: Data) throws {
    guard let status, !(200..<300).contains(status) else { return }
    var message: String?
    if let obj = try? JSONSerialization.jsonObject(with: body) as? JSON {
      let error = obj["error"] as? JSON
      message = (error?["message"] ?? obj["message"] ?? obj["error"]) as? String
    }
    if let key, !key.isEmpty, message?.contains(key) == true { message = nil }
    let reason =
      switch status {
      case 401, 403: "API Key 无效或没有权限"
      case 404: "地址或模型不存在"
      case 408, 504: "服务商超时"
      case 413: "请求过大"
      case 429: "限流或额度不足"
      case 500...599: "服务商内部错误"
      default: "请求被拒绝"
      }
    let detail = message.map { " · " + $0.prefix(240).replacingOccurrences(of: "\n", with: " ") }
    if ContextOverflow.matches(status: status, message: message) {
      throw ContextOverflow(message: "\(provider.name)：上下文超出模型窗口（HTTP \(status)）" + (detail ?? ""))
    }
    throw LoomError("\(provider.name)：\(reason)（HTTP \(status)）" + (detail ?? ""))
  }

  // MARK: Streaming turn

  /// Stream one model request. `onText` receives visible text deltas as they arrive; `poll`
  /// runs between lines and throws to cancel.
  func stream(
    model: String, system: String, messages: [LoomMessage], tools: [ToolSpec],
    onText: (String) throws -> Void, poll: () throws -> Void
  ) throws -> ModelReply {
    let body =
      provider.api == .openai
      ? openAIBody(model: model, system: system, messages: messages, tools: tools)
      : anthropicBody(model: model, system: system, messages: messages, tools: tools)
    let path = provider.api == .openai ? "/chat/completions" : "/messages"
    let stream = ModelStream(try request(path, body: body))
    defer { stream.cancel() }
    // Wait for the status line before treating the body as events.
    while !stream.awaitHead() { try poll() }
    if let status = stream.status, !(200..<300).contains(status) {
      try check(status, try stream.body(limit: 65_536, poll: poll))
    }
    var reply = ModelReply()
    var openAICalls = [Int: LoomToolCall]()
    var anthropicBlocks = [Int: LoomToolCall]()
    while true {
      try poll()
      let next = try stream.nextLine()
      guard case .line(let line) = next else {
        if case .end = next { break }
        continue
      }
      guard line.hasPrefix("data:") else { continue }
      let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
      if payload == "[DONE]" { break }
      guard let event = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? JSON else {
        continue
      }
      if provider.api == .openai {
        try foldOpenAI(event, into: &reply, calls: &openAICalls, onText: onText)
      } else {
        try foldAnthropic(event, into: &reply, blocks: &anthropicBlocks, onText: onText)
        if event["type"] as? String == "message_stop" { break }
      }
    }
    reply.calls =
      provider.api == .openai
      ? openAICalls.sorted { $0.key < $1.key }.map(\.value)
      : anthropicBlocks.sorted { $0.key < $1.key }.map(\.value)
    for i in reply.calls.indices where reply.calls[i].id.isEmpty {
      reply.calls[i].id = "call_" + UUID().uuidString.prefix(8)
    }
    return reply
  }

  // MARK: OpenAI Chat Completions

  func openAIBody(model: String, system: String, messages: [LoomMessage], tools: [ToolSpec]) -> JSON
  {
    var wire: [JSON] = [["role": "system", "content": system]]
    for m in messages {
      switch m.role {
      case .user: wire.append(["role": "user", "content": m.text])
      case .assistant:
        var item: JSON = ["role": "assistant", "content": m.text.isEmpty ? NSNull() : m.text]
        if let calls = m.calls, !calls.isEmpty {
          item["tool_calls"] = calls.map {
            ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": $0.arguments]]
          }
        }
        if let reasoning = m.reasoning, !reasoning.isEmpty { item["reasoning_content"] = reasoning }
        wire.append(item)
      case .tool:
        wire.append(["role": "tool", "tool_call_id": m.callID ?? "", "content": m.text])
      }
    }
    var body: JSON = [
      "model": model, "messages": wire, "stream": true,
      "stream_options": ["include_usage": true],
    ]
    if !tools.isEmpty {
      body["tools"] = tools.map {
        [
          "type": "function",
          "function": ["name": $0.name, "description": $0.description, "parameters": $0.parameters],
        ]
      }
    }
    return body
  }

  private func foldOpenAI(
    _ event: JSON, into reply: inout ModelReply, calls: inout [Int: LoomToolCall],
    onText: (String) throws -> Void
  ) throws {
    if let error = event["error"] as? JSON {
      throw LoomError("\(provider.name)：" + ((error["message"] as? String)?.prefix(240) ?? "模型返回错误"))
    }
    if let model = event["model"] as? String, !model.isEmpty { reply.model = model }
    if let usage = event["usage"] as? JSON {
      let input = usage["prompt_tokens"] as? Int
      let cached =
        (usage["prompt_tokens_details"] as? JSON)?["cached_tokens"] as? Int
        ?? usage["prompt_cache_hit_tokens"] as? Int
      reply.usage = TurnUsage(
        input: input, cached: cached, output: usage["completion_tokens"] as? Int,
        reasoning: (usage["completion_tokens_details"] as? JSON)?["reasoning_tokens"] as? Int,
        context: input)
    }
    guard let choice = (event["choices"] as? [JSON])?.first else { return }
    if let reason = choice["finish_reason"] as? String { reply.stopReason = reason }
    guard let delta = choice["delta"] as? JSON else { return }
    if let thinking = (delta["reasoning_content"] ?? delta["reasoning"]) as? String {
      reply.reasoning += thinking
    }
    if let text = delta["content"] as? String, !text.isEmpty {
      reply.text += text
      try onText(text)
    }
    for call in delta["tool_calls"] as? [JSON] ?? [] {
      let index = call["index"] as? Int ?? calls.count
      var current = calls[index] ?? LoomToolCall(id: "", name: "", arguments: "")
      if let id = call["id"] as? String, !id.isEmpty { current.id = id }
      let function = call["function"] as? JSON
      if let name = function?["name"] as? String, !name.isEmpty { current.name = name }
      if let args = function?["arguments"] as? String { current.arguments += args }
      calls[index] = current
    }
  }

  // MARK: Anthropic Messages

  func anthropicBody(model: String, system: String, messages: [LoomMessage], tools: [ToolSpec])
    -> JSON
  {
    var wire = [JSON]()
    for m in messages {
      switch m.role {
      case .user:
        wire.append(["role": "user", "content": [["type": "text", "text": m.text]]])
      case .assistant:
        var blocks = [JSON]()
        if !m.text.isEmpty { blocks.append(["type": "text", "text": m.text]) }
        for call in m.calls ?? [] {
          let input =
            (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? JSON ?? [:]
          blocks.append(["type": "tool_use", "id": call.id, "name": call.name, "input": input])
        }
        if blocks.isEmpty { blocks.append(["type": "text", "text": "(no output)"]) }
        wire.append(["role": "assistant", "content": blocks])
      case .tool:
        let block: JSON = [
          "type": "tool_result", "tool_use_id": m.callID ?? "", "content": m.text,
          "is_error": m.isError == true,
        ]
        // Results answering one assistant message travel together in one user message.
        if var last = wire.last, last["role"] as? String == "user",
          var content = last["content"] as? [JSON],
          content.allSatisfy({ $0["type"] as? String == "tool_result" })
        {
          content.append(block)
          last["content"] = content
          wire[wire.count - 1] = last
        } else {
          wire.append(["role": "user", "content": [block]])
        }
      }
    }
    var body: JSON = [
      "model": model, "max_tokens": maxTokens, "stream": true, "system": system, "messages": wire,
    ]
    if !tools.isEmpty {
      body["tools"] = tools.map {
        ["name": $0.name, "description": $0.description, "input_schema": $0.parameters]
      }
    }
    return body
  }

  private func foldAnthropic(
    _ event: JSON, into reply: inout ModelReply, blocks: inout [Int: LoomToolCall],
    onText: (String) throws -> Void
  ) throws {
    switch event["type"] as? String {
    case "error":
      let error = event["error"] as? JSON
      throw LoomError("\(provider.name)：" + ((error?["message"] as? String)?.prefix(240) ?? "模型返回错误"))
    case "message_start":
      let message = event["message"] as? JSON
      if let model = message?["model"] as? String { reply.model = model }
      if let usage = message?["usage"] as? JSON {
        let base = usage["input_tokens"] as? Int ?? 0
        let read = usage["cache_read_input_tokens"] as? Int ?? 0
        let write = usage["cache_creation_input_tokens"] as? Int ?? 0
        reply.usage.input = base + read + write
        reply.usage.cached = read
        reply.usage.cacheWrite = write
        reply.usage.context = base + read + write
        reply.usage.output = usage["output_tokens"] as? Int
      }
    case "content_block_start":
      guard let index = event["index"] as? Int, let block = event["content_block"] as? JSON,
        block["type"] as? String == "tool_use"
      else { return }
      blocks[index] = LoomToolCall(
        id: block["id"] as? String ?? "", name: block["name"] as? String ?? "", arguments: "")
    case "content_block_delta":
      guard let delta = event["delta"] as? JSON else { return }
      switch delta["type"] as? String {
      case "text_delta":
        if let text = delta["text"] as? String, !text.isEmpty {
          reply.text += text
          try onText(text)
        }
      case "input_json_delta":
        if let index = event["index"] as? Int, let part = delta["partial_json"] as? String {
          blocks[index]?.arguments += part
        }
      case "thinking_delta":
        if let text = delta["thinking"] as? String { reply.reasoning += text }
      default: break
      }
    case "message_delta":
      if let reason = (event["delta"] as? JSON)?["stop_reason"] as? String {
        reply.stopReason = reason
      }
      if let output = (event["usage"] as? JSON)?["output_tokens"] as? Int {
        reply.usage.output = output
      }
    default: break
    }
  }
}
