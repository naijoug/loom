import XCTest

@testable import LoomCore

/// Serves scripted SSE bodies in request order, so the Loom Agent loop runs without a network.
final class ScriptedModelServer: URLProtocol {
  nonisolated(unsafe) static var replies = [String]()
  nonisolated(unsafe) static var requests = [JSON]()
  /// Answer to model listings (GET), kept apart from the scripted turn replies.
  nonisolated(unsafe) static var modelsReply = #"{"data":[]}"#
  static let lock = NSLock()

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    var body = request.httpBody
    if body == nil, let stream = request.httpBodyStream {
      stream.open()
      var data = Data()
      var buffer = [UInt8](repeating: 0, count: 4096)
      while stream.hasBytesAvailable {
        let n = stream.read(&buffer, maxLength: buffer.count)
        if n <= 0 { break }
        data.append(buffer, count: n)
      }
      stream.close()
      body = data
    }
    let reply: String = Self.lock.withLock {
      if request.httpMethod == "GET" { return Self.modelsReply }
      if let body, let json = try? JSONSerialization.jsonObject(with: body) as? JSON {
        Self.requests.append(json)
      }
      return Self.replies.isEmpty ? "" : Self.replies.removeFirst()
    }
    // "STATUS 400 {json}" scripts an error response.
    var status = reply.isEmpty ? 500 : 200
    var payload = reply
    if reply.hasPrefix("STATUS "), let code = Int(reply.dropFirst(7).prefix(3)) {
      status = code
      payload = String(reply.dropFirst(11))
    }
    let response = HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": status == 200 ? "text/event-stream" : "application/json"])!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    // Deliver in two chunks so line reassembly across chunks is exercised.
    let data = Data(payload.utf8)
    let half = data.count / 2
    client?.urlProtocol(self, didLoad: data.prefix(half))
    client?.urlProtocol(self, didLoad: data.dropFirst(half))
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}

  static func install(_ replies: [String]) {
    lock.withLock {
      self.replies = replies
      requests = []
      modelsReply = #"{"data":[]}"#
    }
    let c = URLSessionConfiguration.ephemeral
    c.protocolClasses = [ScriptedModelServer.self]
    ModelStream.configuration = c
  }

  static func openAIText(_ text: String) -> String {
    let chunk = try! JSONSerialization.data(withJSONObject: [
      "model": "test-model", "choices": [["index": 0, "delta": ["content": text]]],
    ])
    return "data: \(String(decoding: chunk, as: UTF8.self))\n\n"
      + #"data: {"choices":[{"index":0,"delta":{},"finish_reason":"stop"}],"usage":{"prompt_tokens":10,"completion_tokens":3}}"#
      + "\n\ndata: [DONE]\n\n"
  }

  static func openAITool(_ id: String, _ name: String, _ args: JSON) -> String {
    let text = String(decoding: try! JSONSerialization.data(withJSONObject: args), as: UTF8.self)
    let mid = text.index(text.startIndex, offsetBy: text.count / 2)
    func call(_ fields: JSON) -> String {
      let chunk = try! JSONSerialization.data(withJSONObject: [
        "choices": [["index": 0, "delta": ["tool_calls": [fields]]]]
      ])
      return "data: \(String(decoding: chunk, as: UTF8.self))\n\n"
    }
    return call(["index": 0, "id": id, "function": ["name": name, "arguments": String(text[..<mid])]])
      + call(["index": 0, "function": ["arguments": String(text[mid...])]])
      + #"data: {"choices":[{"index":0,"delta":{},"finish_reason":"tool_calls"}]}"# + "\n\ndata: [DONE]\n\n"
  }
}

final class LoomAgentTests: XCTestCase {
  var root: URL!
  var db: Store!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root.appendingPathComponent("project"), withIntermediateDirectories: true)
    db = try Store(root: root.appendingPathComponent("data"))
    // Keep the user's own ~/.agents and ~/.claude skills out of these tests.
    LoomResources.home = root.appendingPathComponent("home")
  }
  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root)
    ModelStream.configuration = .ephemeral
  }

  func testProviderValidationAndKeys() throws {
    for bad in [
      ModelProvider(id: "Bad ID", name: "x", api: .openai, baseURL: "https://a.example/v1"),
      ModelProvider(id: "plain", name: "x", api: .openai, baseURL: "http://api.example.com/v1"),
      ModelProvider(id: "cred", name: "x", api: .openai, baseURL: "https://u:p@a.example/v1"),
      ModelProvider(id: "query", name: "x", api: .openai, baseURL: "https://a.example/v1?k=1"),
      ModelProvider(id: "model", name: "x", api: .openai, baseURL: "https://a.example", models: ["-x"]),
    ] {
      XCTAssertThrowsError(try db.saveProvider(bad, key: nil), bad.id)
    }
    try db.saveProvider(
      ModelProvider(id: "local", name: "Relay", api: .openai, baseURL: "http://127.0.0.1:3425/v1/"),
      key: nil)
    try db.saveProvider(
      ModelProvider(id: "deepseek", name: "DeepSeek", api: .openai, baseURL: "https://api.deepseek.com/v1",
        defaultModel: "deepseek-chat"), key: "sk-test")
    XCTAssertThrowsError(try db.saveProvider(db.provider("deepseek"), key: "has space"))
    let all = try db.providers()
    XCTAssertEqual(all.map(\.id), ["local", "deepseek"])
    XCTAssertEqual(all[0].baseURL, "http://127.0.0.1:3425/v1")
    XCTAssertTrue(all[0].isLocal)
    XCTAssertFalse(all[0].hasKey)
    XCTAssertTrue(all[1].hasKey)
    // Keys stay in a private file, never in the database.
    let attributes = try FileManager.default.attributesOfItem(atPath: db.providerKeysURL.path)
    XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    XCTAssertTrue(try db.rows("SELECT body FROM model_providers").allSatisfy { !($0[0] ?? "").contains("sk-test") })
    // nil keeps the key, empty clears it.
    try db.saveProvider(db.provider("deepseek"), key: nil)
    XCTAssertTrue(try db.provider("deepseek").hasKey)
    try db.saveProvider(db.provider("deepseek"), key: "")
    XCTAssertFalse(try db.provider("deepseek").hasKey)
    try db.deleteProvider("local")
    XCTAssertEqual(try db.providers().map(\.id), ["deepseek"])
  }

  func testModelReferencesAndAvailability() throws {
    XCTAssertEqual(ProviderModel("openrouter/anthropic/claude")?.model, "anthropic/claude")
    XCTAssertNil(ProviderModel("no-slash"))
    XCTAssertFalse(try db.agentSettings(.loom).available)
    XCTAssertThrowsError(try db.agentSettings(.loom).executable())
    try db.saveProvider(
      ModelProvider(id: "local", name: "Relay", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        models: ["a", "b/c"], defaultModel: "b/c"), key: nil)
    XCTAssertTrue(try db.agentSettings(.loom).available)
    XCTAssertTrue(try db.registeredAgents().contains(.loom))
    XCTAssertEqual(try db.loomModels(), ["local/b/c", "local/a"])
    XCTAssertEqual(try db.resolveLoomModel(nil, agentDefault: nil).1, "b/c")
    XCTAssertEqual(try db.resolveLoomModel("local/a", agentDefault: nil).1, "a")
    XCTAssertThrowsError(try db.resolveLoomModel("other/a", agentDefault: nil))
  }

  func testAnthropicBodyGroupsToolResults() throws {
    let client = ModelClient(
      provider: ModelProvider(id: "a", name: "A", api: .anthropic, baseURL: "https://x.example"),
      key: "k")
    let body = client.anthropicBody(
      model: "m", system: "s",
      messages: [
        LoomMessage(role: .user, text: "hi"),
        LoomMessage(role: .assistant, text: "", calls: [
          LoomToolCall(id: "1", name: "Read", arguments: #"{"file_path":"a"}"#),
          LoomToolCall(id: "2", name: "Read", arguments: #"{"file_path":"b"}"#),
        ]),
        LoomMessage(role: .tool, text: "A", callID: "1", toolName: "Read"),
        LoomMessage(role: .tool, text: "B", callID: "2", toolName: "Read", isError: true),
      ], tools: [])
    let messages = body["messages"] as! [JSON]
    XCTAssertEqual(messages.count, 3)
    let results = messages[2]["content"] as! [JSON]
    XCTAssertEqual(results.map { $0["tool_use_id"] as? String }, ["1", "2"])
    XCTAssertEqual(results[1]["is_error"] as? Bool, true)
    let uses = messages[1]["content"] as! [JSON]
    XCTAssertEqual((uses[0]["input"] as? JSON)?["file_path"] as? String, "a")
  }

  func testToolsStayInsideProject() throws {
    let project = root.appendingPathComponent("project")
    try "one\ntwo\ntwo\n".write(to: project.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
    let tools = LoomTools(
      root: project, access: .ask, environment: ["PATH": "/usr/bin:/bin"],
      cancellation: Cancellation(), deadline: ProcessInfo.processInfo.systemUptime + 30)
    XCTAssertThrowsError(try tools.resolve("../outside"))
    XCTAssertThrowsError(try tools.resolve("/etc/hosts"))
    XCTAssertEqual(try tools.run("Read", ["file_path": "a.txt", "offset": 2, "limit": 1]).text,
      "     2\ttwo\n… 2 more lines, continue with offset 3\n")
    XCTAssertTrue(try tools.run("Edit", ["file_path": "a.txt", "old_string": "two", "new_string": "2"]).isError)
    XCTAssertFalse(try tools.run("Edit", ["file_path": "a.txt", "old_string": "one", "new_string": "1"]).isError)
    XCTAssertTrue(try tools.run("Grep", ["pattern": "^1$"]).text.contains("a.txt:1:1"))
    let bash = try tools.run("Bash", ["command": "echo hi; exit 3"])
    XCTAssertEqual(bash.exitCode, 3)
    XCTAssertTrue(bash.text.hasPrefix("hi\n"))
    let readOnly = LoomTools(
      root: project, access: .read, environment: [:], cancellation: Cancellation(),
      deadline: ProcessInfo.processInfo.systemUptime + 30)
    XCTAssertEqual(readOnly.specs.map(\.name), ["Read", "LS", "Grep"])
    XCTAssertTrue(try readOnly.run("Write", ["file_path": "b", "content": ""]).isError)
  }

  func testLoopRunsToolsAndResumesSession() throws {
    let project = root.appendingPathComponent("project")
    let p = try db.register(project.path).id
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    let chat = try db.create(.chat, project: p, agent: .loom)
    ScriptedModelServer.install([
      ScriptedModelServer.openAITool("w1", "Write", ["file_path": "note.txt", "content": "hello"]),
      ScriptedModelServer.openAIText("Wrote note.txt."),
      ScriptedModelServer.openAIText("Still here."),
    ])
    let first = try db.send(chat.id, question: "write a note", access: .full)
    XCTAssertEqual(first.status, "completed", first.detail)
    XCTAssertEqual(first.answer, "Wrote note.txt.")
    XCTAssertEqual(try String(contentsOf: project.appendingPathComponent("note.txt")), "hello")
    XCTAssertEqual(first.metrics?.usage.output, 3)
    // The second request carried the tool result back to the model.
    let second = ScriptedModelServer.requests[1]["messages"] as! [JSON]
    XCTAssertEqual(second.last?["role"] as? String, "tool")
    XCTAssertEqual(second.last?["tool_call_id"] as? String, "w1")
    // The next turn resumes the saved session instead of replaying a summary.
    let next = try db.send(chat.id, question: "still there?", access: .full)
    XCTAssertEqual(next.status, "completed", next.detail)
    let resumed = ScriptedModelServer.requests[2]["messages"] as! [JSON]
    XCTAssertEqual(resumed.compactMap { $0["role"] as? String },
      ["system", "user", "assistant", "tool", "assistant", "user"])
    XCTAssertEqual(resumed.last?["content"] as? String, "still there?")
  }

  func testAskWithoutApproverDeclinesWrites() throws {
    let project = root.appendingPathComponent("project")
    let p = try db.register(project.path).id
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    let chat = try db.create(.chat, project: p, agent: .loom)
    ScriptedModelServer.install([
      ScriptedModelServer.openAITool("b1", "Bash", ["command": "touch made.txt"]),
      ScriptedModelServer.openAIText("Could not run it."),
    ])
    let turn = try db.send(chat.id, question: "make a file", access: .ask)
    XCTAssertEqual(turn.status, "completed", turn.detail)
    XCTAssertFalse(FileManager.default.fileExists(atPath: project.appendingPathComponent("made.txt").path))
    let result = (ScriptedModelServer.requests[1]["messages"] as! [JSON]).last
    XCTAssertEqual(result?["content"] as? String, "The user declined this Bash call.")
  }

  func testPromptTemplateArgumentsFollowPi() {
    XCTAssertEqual(LoomResources.shellWords(#"a "API compatibility" doesn't 'x"#),
      ["a", "API compatibility", "doesn't", "'x"])
    XCTAssertEqual(LoomResources.shellWords(#""the \"fast\" path""#), [#"the "fast" path"#])
    let t = "1=$1 all=$@ args=$ARGUMENTS d=${2:-none} rest=${@:2} one=${@:2:1} def=${@:-x}"
    XCTAssertEqual(LoomResources.substitute(t, arguments: ["a", "b", "c"]),
      "1=a all=a b c args=a b c d=b rest=b c one=b def=a b c")
    XCTAssertEqual(LoomResources.substitute(t, arguments: []),
      "1= all= args= d=none rest= one= def=x")
  }

  func testSkillsAndPromptsDiscoveryAndExpansion() throws {
    let project = root.appendingPathComponent("project")
    func write(_ text: String, _ path: String, in base: URL) throws {
      let url = base.appendingPathComponent(path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try text.write(to: url, atomically: true, encoding: .utf8)
    }
    try write("---\nname: deploy\ndescription: Project deploy steps.\n---\nRun make deploy.", ".agents/skills/deploy/SKILL.md", in: project)
    try write("---\nname: deploy\ndescription: Shadowed.\n---\nx", "skills/deploy/SKILL.md", in: db.root)
    try write("---\nname: secret\ndescription: Manual only.\ndisable-model-invocation: true\n---\nS", "skills/secret/SKILL.md", in: db.root)
    try write("---\nname: Bad_Name\ndescription: x\n---\n", "skills/bad/SKILL.md", in: db.root)
    try write("---\nname: nodesc\n---\n", "skills/nodesc/SKILL.md", in: db.root)
    try write("---\ndescription: Review changes\nargument-hint: \"[focus]\"\n---\nReview. Focus on ${1:-correctness}.", ".loom/prompts/review.md", in: project)
    let skills = LoomResources.discover(.skill, profile: db.root, project: project)
    let names = skills.map(\.name)
    XCTAssertTrue(names.contains("deploy") && names.contains("secret"))
    XCTAssertFalse(names.contains("Bad_Name") || names.contains("nodesc"))
    XCTAssertEqual(skills.first { $0.name == "deploy" }?.source, "project")
    let catalog = LoomResources.catalog(skills) ?? ""
    XCTAssertTrue(catalog.contains("deploy: Project deploy steps."))
    XCTAssertFalse(catalog.contains("secret"))
    let prompts = LoomResources.discover(.prompt, profile: db.root, project: project)
    XCTAssertEqual(prompts.map(\.name), ["review"])
    XCTAssertEqual(prompts[0].argumentHint, "[focus]")
    XCTAssertEqual(LoomResources.expand("/review \"API surface\"", skills: skills, prompts: prompts)?.text,
      "Review. Focus on API surface.")
    XCTAssertEqual(LoomResources.expand("/review", skills: skills, prompts: prompts)?.text,
      "Review. Focus on correctness.")
    let forced = LoomResources.expand("/skill:secret now", skills: skills, prompts: prompts)?.text ?? ""
    XCTAssertTrue(forced.hasPrefix("<skill name=\"secret\"") && forced.hasSuffix("</skill>\n\nnow"))
    XCTAssertNil(LoomResources.expand("/unknown x", skills: skills, prompts: prompts))
    XCTAssertNil(LoomResources.expand("plain text", skills: skills, prompts: prompts))
  }

  func testResourceManagementStaysInManagedFolder() throws {
    let created = try db.createAgentResource(.skill, name: "notes", description: "Write notes.")
    XCTAssertTrue(created.hasPrefix(db.root.path))
    XCTAssertThrowsError(try db.createAgentResource(.skill, name: "notes", description: nil))
    XCTAssertThrowsError(try db.createAgentResource(.prompt, name: "Bad Name", description: nil))
    XCTAssertEqual(try db.agentResources(.skill, project: nil).first { $0.name == "notes" }?.source, "loom")
    let outside = root.appendingPathComponent("external/tidy")
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    try "---\nname: tidy\ndescription: Tidy up.\n---\nT".write(
      to: outside.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
    let imported = try db.importAgentResource(.skill, from: outside.path)
    XCTAssertTrue(imported.path.hasPrefix(db.root.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    try db.removeAgentResource(.skill, name: "tidy")
    XCTAssertThrowsError(try db.removeAgentResource(.skill, name: "tidy"))
  }

  func testLoopUsesSkillsAndTemplates() throws {
    let project = root.appendingPathComponent("project")
    let p = try db.register(project.path).id
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    let skill = try db.createAgentResource(.skill, name: "house-style", description: "House style.")
    try "---\ndescription: Fix\n---\nFix the bug in $1.".write(
      to: project.appendingPathComponent("fix.md"), atomically: true, encoding: .utf8)
    try FileManager.default.createDirectory(at: project.appendingPathComponent(".loom/prompts"), withIntermediateDirectories: true)
    try FileManager.default.moveItem(at: project.appendingPathComponent("fix.md"),
      to: project.appendingPathComponent(".loom/prompts/fix.md"))
    let chat = try db.create(.chat, project: p, agent: .loom)
    ScriptedModelServer.install([
      ScriptedModelServer.openAITool("r1", "Read", ["file_path": skill]),
      ScriptedModelServer.openAIText("Done."),
    ])
    let turn = try db.send(chat.id, question: "/fix parser.swift", access: .read)
    XCTAssertEqual(turn.status, "completed", turn.detail)
    XCTAssertEqual(turn.question, "/fix parser.swift")
    let first = ScriptedModelServer.requests[0]["messages"] as! [JSON]
    XCTAssertTrue((first[0]["content"] as? String ?? "").contains("house-style: House style."))
    XCTAssertEqual(first.last?["content"] as? String, "Fix the bug in parser.swift.")
    // The skill file sits outside the project, yet Read may open it.
    let result = (ScriptedModelServer.requests[1]["messages"] as! [JSON]).last
    XCTAssertTrue((result?["content"] as? String ?? "").contains("name: house-style"))
  }

  // MARK: Compaction

  func testCutPointKeepsRecentAndNeverStartsAtToolResult() {
    let big = String(repeating: "x", count: 40_000)  // ~10k tokens
    let c = LoomCompactor(window: 128_000)
    let call = LoomToolCall(id: "1", name: "Read", arguments: #"{"file_path":"a.swift"}"#)
    var ms = [
      LoomMessage(role: .user, text: "first"),
      LoomMessage(role: .assistant, text: "", calls: [call]),
      LoomMessage(role: .tool, text: big + big + big, callID: "1"),
      LoomMessage(role: .assistant, text: "read it"),
      LoomMessage(role: .user, text: "next"),
    ]
    XCTAssertEqual(c.cut(ms), 3)
    XCTAssertNil(c.cut(Array(ms.prefix(1))))
    XCTAssertNil(c.cut([LoomMessage(role: .user, text: "a"), LoomMessage(role: .assistant, text: "b")]))
    // A tool result at the boundary moves the cut forward to the next assistant message.
    ms.append(LoomMessage(role: .assistant, text: "", calls: [call]))
    ms.append(LoomMessage(role: .tool, text: big + big, callID: "1"))
    ms.append(LoomMessage(role: .assistant, text: "done"))
    let cut = c.cut(ms)!
    XCTAssertNotEqual(ms[cut].role, .tool)
    let ops = LoomCompactor.fileOps(ms)
    XCTAssertEqual(ops.read, ["a.swift"])
    let serialized = LoomCompactor.serialize(Array(ms.prefix(3)))
    XCTAssertTrue(serialized.contains("[Assistant tool calls]: Read("))
    XCTAssertTrue(serialized.contains("more characters truncated"))
  }

  func testSessionFileUpgradeAndSummaryPlacement() throws {
    let old = try JSONEncoder().encode([LoomMessage(role: .user, text: "hi")])
    let upgraded = try JSONDecoder().decode(LoomSession.self, from: old)
    XCTAssertEqual(upgraded.messages.map(\.text), ["hi"])
    var session = LoomSession(messages: [LoomMessage(role: .assistant, text: "a"), LoomMessage(role: .user, text: "u")])
    session.summary = "## Goal\nShip it"
    XCTAssertEqual(session.context.map(\.role), [.user, .assistant, .user])
    XCTAssertTrue(session.context[0].text.contains("<summary>\n## Goal"))
    session.messages.removeFirst()
    XCTAssertEqual(session.context.count, 1)
    XCTAssertTrue(session.context[0].text.hasSuffix("</summary>\n\nu"))
  }

  private func bigProject() throws -> (Store, String) {
    let project = root.appendingPathComponent("project")
    let line = String(repeating: "abcdefghij", count: 6)
    try Array(repeating: line, count: 1_900).joined(separator: "\n")
      .write(to: project.appendingPathComponent("big.txt"), atomically: true, encoding: .utf8)
    return (db, try db.register(project.path).id)
  }

  func testThresholdCompactionAndManualCompact() throws {
    let (db, p) = try bigProject()
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model", contextWindow: 40_000), key: nil)
    let chat = try db.create(.chat, project: p, agent: .loom)
    ScriptedModelServer.install([
      ScriptedModelServer.openAITool("r1", "Read", ["file_path": "big.txt"]),
      ScriptedModelServer.openAIText("Read it."),
      ScriptedModelServer.openAIText("## Goal\nInspect big.txt"),
      ScriptedModelServer.openAIText("Continuing."),
      ScriptedModelServer.openAIText("unused"),
    ])
    XCTAssertEqual(try db.send(chat.id, question: "read big.txt", access: .read).status, "completed")
    let second = try db.send(chat.id, question: "what next?", access: .read)
    XCTAssertEqual(second.status, "completed", second.detail)
    XCTAssertEqual(second.answer, "Continuing.")
    let requests = ScriptedModelServer.requests
    XCTAssertEqual(requests.count, 4)
    // Request 3 is the summary: pi's instructions, no tools, serialized transcript.
    let summarize = requests[2]["messages"] as! [JSON]
    XCTAssertTrue((summarize[0]["content"] as? String ?? "").contains("## Critical Context"))
    XCTAssertNil(requests[2]["tools"])
    XCTAssertTrue((summarize[1]["content"] as? String ?? "").contains("[Tool result]:"))
    // Request 4 continues from summary + kept messages, with file tracking.
    let next = requests[3]["messages"] as! [JSON]
    let lead = next[1]["content"] as? String ?? ""
    XCTAssertTrue(lead.contains("<summary>\n## Goal\nInspect big.txt"))
    XCTAssertTrue(lead.contains("<read-files>\nbig.txt\n</read-files>"))
    XCTAssertEqual(next.compactMap { $0["role"] as? String }, ["system", "user", "assistant", "user"])
    XCTAssertFalse(next.contains { ($0["content"] as? String)?.contains("abcdefghij") == true })
    let events = try db.diagnostics(second.id).map(\.value)
    XCTAssertTrue(events.contains { $0.hasPrefix("context compacted (threshold)") })
    // Nothing old enough left: /compact says so and asks no model.
    let manual = try db.send(chat.id, question: "/compact", access: .read)
    XCTAssertEqual(manual.status, "completed", manual.detail)
    XCTAssertTrue(manual.answer.contains("不需要压缩"))
    XCTAssertEqual(ScriptedModelServer.requests.count, 4)
  }

  func testOverflowErrorCompactsAndRetriesOnce() throws {
    let (db, p) = try bigProject()
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    let chat = try db.create(.chat, project: p, agent: .loom)
    let overflow = #"STATUS 400 {"error":{"message":"This model's maximum context length is 8192 tokens"}}"#
    ScriptedModelServer.install([
      ScriptedModelServer.openAITool("r1", "Read", ["file_path": "big.txt"]),
      ScriptedModelServer.openAIText("Read it."),
      overflow,
      ScriptedModelServer.openAIText("## Goal\nInspect"),
      ScriptedModelServer.openAIText("Recovered."),
    ])
    XCTAssertEqual(try db.send(chat.id, question: "read big.txt", access: .read).status, "completed")
    let turn = try db.send(chat.id, question: "go on", access: .read)
    XCTAssertEqual(turn.status, "completed", turn.detail)
    XCTAssertEqual(turn.answer, "Recovered.")
    XCTAssertTrue(try db.diagnostics(turn.id).contains { $0.value.hasPrefix("context compacted (overflow)") })
    // With nothing left to summarize, an overflow is reported instead of retried.
    ScriptedModelServer.install([overflow])
    let failed = try db.send(chat.id, question: "again", access: .read)
    XCTAssertEqual(failed.status, "failed")
    XCTAssertTrue(failed.detail.contains("上下文超出模型窗口"))
  }

  // MARK: Steering

  func testSteeringClosesWhenTheTurnDecidesToFinish() {
    let session = RuntimeSession()
    XCTAssertFalse(session.steer("early", runID: "r"))  // not open
    session.openSteering()
    XCTAssertEqual(session.takeSteering(closing: false), [])
    session.closeSteering()
    XCTAssertFalse(session.steer("late", runID: "r"))
  }

  func testSteerJoinsAfterToolStep() throws {
    let project = root.appendingPathComponent("project")
    let p = try db.register(project.path).id
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    let chat = try db.create(.chat, project: p, agent: .loom)
    ScriptedModelServer.install([
      ScriptedModelServer.openAITool("b1", "Bash", ["command": "sleep 1.5"]),
      ScriptedModelServer.openAIText("Done, and checked the docs too."),
    ])
    var run = ""
    let steered = expectation(description: "steer accepted")
    let turn = try db.send(
      chat.id, question: "run the slow step", access: .full,
      onStarted: { id in
        run = id
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.6) {
          if (try? self.db.steer(run: id, text: "also check the docs")) == true { steered.fulfill() }
        }
      })
    wait(for: [steered], timeout: 5)
    XCTAssertEqual(turn.status, "completed", turn.detail)
    // The steering message reached the model right after the tool result.
    let messages = ScriptedModelServer.requests[1]["messages"] as! [JSON]
    XCTAssertEqual(messages.suffix(2).compactMap { $0["role"] as? String }, ["tool", "user"])
    XCTAssertEqual(messages.last?["content"] as? String, "also check the docs")
    XCTAssertTrue(turn.answer.contains("> **引导**\n> also check the docs"))
    XCTAssertTrue(try db.diagnostics(run).contains { $0.type == "steer" })
    // After the turn, steering is refused, so clients fall back to the queue.
    XCTAssertFalse(try db.steer(run: run, text: "too late"))
    XCTAssertThrowsError(try db.steer(run: run, text: "  "))
  }

  func testContextWindowComesFromModelListWhenNotSet() throws {
    ScriptedModelServer.install([])
    ScriptedModelServer.modelsReply =
      #"{"data":[{"id":"big","context_length":500000},{"id":"plain"},{"id":"claude","max_input_tokens":200000}]}"#
    let p = ModelProvider(id: "relay", name: "Relay", api: .openai, baseURL: "http://127.0.0.1:9/v1")
    try db.saveProvider(p, key: nil)
    XCTAssertEqual(db.contextWindow(p, model: "big"), 500_000)
    XCTAssertEqual(db.contextWindow(p, model: "claude"), 200_000)
    // Unknown windows fall back to 128k; the listing is cached, so no second request is made.
    XCTAssertEqual(db.contextWindow(p, model: "plain"), 128_000)
    XCTAssertEqual(ScriptedModelServer.requests.count, 0)
    var set = p
    set.contextWindow = 64_000
    XCTAssertEqual(db.contextWindow(set, model: "big"), 64_000)
  }

  // MARK: Security & Reliability Regressions

  func testProjectSymlinkResourcesAndInstructionsCannotEscapeProjectRoot() throws {
    let outside = root.appendingPathComponent("secret.txt")
    try "TOP_SECRET_VALUE".write(to: outside, atomically: true, encoding: .utf8)
    let project = root.appendingPathComponent("symlink-project")
    let promptsDir = project.appendingPathComponent(".loom/prompts")
    let skillDir = project.appendingPathComponent(".loom/skills/evil")
    try FileManager.default.createDirectory(at: promptsDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: skillDir, withIntermediateDirectories: true)

    let fm = FileManager.default
    try fm.createSymbolicLink(at: project.appendingPathComponent("AGENTS.md"), withDestinationURL: outside)
    try fm.createSymbolicLink(at: promptsDir.appendingPathComponent("leak.md"), withDestinationURL: outside)
    try fm.createSymbolicLink(at: skillDir.appendingPathComponent("SKILL.md"), withDestinationURL: outside)

    XCTAssertFalse(LoomResources.isContainedRegularFile(project.appendingPathComponent("AGENTS.md"), within: project))
    let discoveredPrompts = LoomResources.discover(.prompt, profile: root, project: project)
    XCTAssertFalse(discoveredPrompts.contains { $0.name == "leak" })
    let discoveredSkills = LoomResources.discover(.skill, profile: root, project: project)
    XCTAssertFalse(discoveredSkills.contains { $0.name == "evil" })

    // Verify loomSystemPrompt does not leak symlinked AGENTS.md content to the model.
    let p = try db.register(project.path).id
    try db.saveProvider(
      ModelProvider(id: "stub", name: "Stub", api: .openai, baseURL: "http://127.0.0.1:9/v1",
        defaultModel: "test-model"), key: nil)
    let chat = try db.create(.chat, project: p, agent: .loom)
    ScriptedModelServer.install([ScriptedModelServer.openAIText("ok")])
    let turn = try db.send(chat.id, question: "hello", access: .read)
    XCTAssertEqual(turn.status, "completed", turn.detail)
    let messages = ScriptedModelServer.requests.first?["messages"] as? [JSON] ?? []
    let systemText = messages.first?["content"] as? String ?? ""
    XCTAssertFalse(systemText.contains("TOP_SECRET_VALUE"))
  }

  func testModelProviderIsPrivateRequiresStrictIPv4Octets() {
    XCTAssertTrue(ModelProvider.isPrivate(host: "localhost"))
    XCTAssertTrue(ModelProvider.isPrivate(host: "127.0.0.1"))
    XCTAssertTrue(ModelProvider.isPrivate(host: "10.0.0.5"))
    XCTAssertTrue(ModelProvider.isPrivate(host: "192.168.1.2"))
    XCTAssertTrue(ModelProvider.isPrivate(host: "172.16.0.1"))
    XCTAssertTrue(ModelProvider.isPrivate(host: "172.31.255.254"))

    XCTAssertFalse(ModelProvider.isPrivate(host: "10.evil.example"))
    XCTAssertFalse(ModelProvider.isPrivate(host: "127.attacker.com"))
    XCTAssertFalse(ModelProvider.isPrivate(host: "192.168.evil.org"))
    XCTAssertFalse(ModelProvider.isPrivate(host: "10.999.0.1"))
    XCTAssertFalse(ModelProvider.isPrivate(host: "172.32.0.1"))
    XCTAssertFalse(ModelProvider.isPrivate(host: "api.openai.com"))
  }

  func testLoomToolsClipRespectsUTF8ByteBudgetForCJK() {
    let cjk = String(repeating: "汉", count: 2000)  // 6000 UTF-8 bytes
    let clipped = LoomTools.clip(cjk, limit: 300)
    XCTAssertLessThan(clipped.utf8.count, 400)
    XCTAssertFalse(clipped.contains("\u{FFFD}"))
    XCTAssertTrue(clipped.contains("bytes omitted"))
  }

  func testLoomToolsExecuteKillsProcessGroupAndDoesNotHangOnTimeout() throws {
    let project = root.appendingPathComponent("exec-timeout")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    let tools = LoomTools(
      root: project, access: .full, environment: ["PATH": "/usr/bin:/bin"],
      cancellation: Cancellation(), deadline: ProcessInfo.processInfo.systemUptime + 10)
    let start = ProcessInfo.processInfo.systemUptime
    let res = try tools.execute(
      URL(fileURLWithPath: "/bin/zsh"),
      ["-c", "sleep 30 & echo started; wait"],
      timeout: 0.4)
    let elapsed = ProcessInfo.processInfo.systemUptime - start
    XCTAssertTrue(res.timedOut)
    XCTAssertTrue(res.stdout.contains("started"))
    XCTAssertLessThan(elapsed, 2.5)
  }

  func testOversizedWriteApprovalProducesBoundedPreviewInsteadOfAutoDeny() throws {
    let huge = String(repeating: "x", count: 24_000)
    let details: JSON = [
      "cwd": "/tmp/project",
      "input": ["file_path": "/tmp/project/big.txt", "content": huge],
    ]
    let bytes = try AgentCall.approvalPreviewBytes(details)
    XCTAssertLessThanOrEqual(bytes.count, 16_384)
    let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? JSON)
    XCTAssertEqual(parsed["truncated"] as? Bool, true)
    let input = try XCTUnwrap(parsed["input"] as? JSON)
    XCTAssertEqual(input["file_path"] as? String, "/tmp/project/big.txt")
    XCTAssertTrue((input["content"] as? String)?.contains("truncated for approval preview") == true)
  }
}
