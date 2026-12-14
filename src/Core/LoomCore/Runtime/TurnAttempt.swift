import Foundation

/// A missing change keeps the conversation's model. A nil target explicitly
/// resolves the agent default on the server at admission time.
public struct ChatModelChange: Equatable, Sendable {
  public let expected: String?
  public let target: String?

  public init(expected: String?, target: String?) {
    self.expected = expected
    self.target = target
  }

  static func parse(_ fields: Fields) throws -> Self? {
    if fields["expectedModel"] == nil && fields["nextModel"] == nil { return nil }
    guard let expected = fields["expectedModel"], let target = fields["nextModel"] else {
      throw LoomError("切换模型需要同时提供原模型和目标模型。")
    }
    return Self(expected: expected.isEmpty ? nil : expected, target: target.isEmpty ? nil : target)
  }
}

public struct TurnAttempt: Codable {
  public let retryOf: String?
  public let requestedModel: String?
  public let reportedModel: String?
  public let modelChanged: Bool
}

extension Store {
  func applying(
    _ change: ChatModelChange?, to original: Conversation, defaultModel: String?
  ) throws -> Conversation {
    guard let change else { return original }
    guard original.kind == .chat, !original.agent.isCustomACP else {
      throw LoomError("此会话不支持切换模型。")
    }
    guard original.model == change.expected else {
      throw LoomError("会话模型已在其他窗口更改，请重新选择模型。")
    }
    var updated = original
    updated.model = change.target ?? defaultModel
    try validateModel(updated.model)
    return updated
  }
}
