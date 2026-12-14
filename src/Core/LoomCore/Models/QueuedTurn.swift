import Foundation

/// A next-turn message waiting in loomd's per-conversation queue, and its lifecycle state.

extension AccessMode {
  /// Permission mode safe to persist in queued turns.
  /// `full` is NEVER persisted and always downgrades to `ask`.
  public var persistedForQueue: AccessMode {
    self == .full ? .ask : self
  }
}

public enum QueuedTurnState: String, Codable, Equatable, Sendable {
  case queued
  case paused
  case dispatching
}

public struct QueuedTurn: Codable, Equatable, Identifiable, Sendable {
  public let id: String
  public let conversation: String
  public let position: Int
  public var question: String
  public var attachments: [String]
  /// Persisted permission intent. Never `.full` (strictly downgraded to `.ask`).
  public var access: AccessMode
  public var expectedModel: String?
  public var nextModel: String?
  public var modelSpecified: Bool
  /// Stable idempotency request ID reused when dispatched to `run.start` / `Store.send`.
  public let request: String
  public var state: QueuedTurnState
  public var notice: String?
  public let createdAt: Double
  public var updatedAt: Double

  public var modelChange: ChatModelChange? {
    modelSpecified ? ChatModelChange(expected: expectedModel, target: nextModel) : nil
  }

  public init(
    id: String, conversation: String, position: Int, question: String,
    attachments: [String] = [], access: AccessMode, expectedModel: String? = nil,
    nextModel: String? = nil, modelSpecified: Bool = false, request: String,
    state: QueuedTurnState = .queued, notice: String? = nil, createdAt: Double, updatedAt: Double
  ) {
    self.id = id
    self.conversation = conversation
    self.position = position
    self.question = question
    self.attachments = attachments
    self.access = access.persistedForQueue
    self.expectedModel = expectedModel
    self.nextModel = nextModel
    self.modelSpecified = modelSpecified
    self.request = request
    self.state = state
    self.notice = notice
    self.createdAt = createdAt
    self.updatedAt = updatedAt
  }
}
