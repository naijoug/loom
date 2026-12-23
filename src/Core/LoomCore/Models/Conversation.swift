import Darwin
import Foundation
import LoomSystem

/// Core records shared by every layer: projects, conversations, turns, run events and LoomError.

public struct LoomError: LocalizedError {
  public let message: String
  public init(_ message: String) { self.message = message }
  public var errorDescription: String? { message }
}

public struct Project: Codable, Identifiable {
  public let id, path: String
  /// Set when the folder is a git worktree of another project.
  public var worktree: WorktreeLink? = nil
  public var name: String { worktree?.name ?? URL(fileURLWithPath: path).lastPathComponent }
}

public enum Kind: String, Codable, CaseIterable, Sendable { case chat, research }

public struct Conversation: Codable, Equatable, Identifiable {
  public let id, title: String
  public let kind: Kind
  public let project: String?
  public let agent: Agent
  public internal(set) var model: String?
  let native: String?
  /// Nil from a loomd without conversation management.
  public var pinned: Bool? = nil
  public var archived: Bool? = nil
  /// When the last turn ended or started; nil without one, or for turns recorded without times.
  public var updated: Double? = nil
}

public struct Turn: Codable, Identifiable {
  public let id, request, question: String
  public internal(set) var answer: String
  public let status, detail: String
  public internal(set) var tools: [String]
  /// Timing and usage; nil for turns recorded before Loom kept them.
  public var metrics: TurnMetrics? = nil
  /// Why a failed turn failed.
  public var errorKind: ErrorKind? = nil
  /// Absent for history recorded before per-turn model tracking.
  public var attempt: TurnAttempt? = nil
  /// Files the turn changed, from its checkpoint; nil when none was taken.
  public var changes: ChangeSummary? = nil
}

public struct RunEvent: Codable {
  public let type, runID, value: String
  /// What a tool event did, when the reader asked for details.
  public var tool: ToolEvent? = nil
  public init(_ type: String, _ runID: String, _ value: String = "") {
    self.type = type
    self.runID = runID
    self.value = value
  }
}
