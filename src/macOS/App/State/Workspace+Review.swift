import LoomCore
import SwiftUI

/// Reviewing an agent's work: undo, uncommitted changes, commits, project checks, and comments
/// waiting to be sent. An older loomd hides what it does not support.
extension Workspace {
  /// The open conversation's project; nil for a bot, whose workspace is not a code project.
  var reviewProject: String? {
    guard let item, item.kind == .chat, bot(for: item.id) == nil else { return nil }
    return item.project
  }

  /// Runs loomd work off the main thread.
  func background<T: Sendable>(_ work: @escaping @Sendable (DaemonClient) throws -> T) async throws -> T {
    guard let db else { throw LoomError("后台服务未连接。") }
    return try await Task.detached(priority: .userInitiated) { try work(db) }.value
  }

  /// Reads the open conversation's check results and its project's settings.
  func refreshChecks() {
    guard checksSupported, let id = selected, let project = reviewProject else {
      if !checkRuns.isEmpty { checkRuns = [] }
      if checkSettings != nil { checkSettings = nil }
      return
    }
    checksTask?.cancel()
    checksTask = Task {
      guard
        let (runs, settings) = try? await background({
          (try $0.checkRuns(id), try $0.checkSettings(project))
        }), !Task.isCancelled, selected == id
      else { return }
      if runs != checkRuns { checkRuns = runs }
      if settings != checkSettings { checkSettings = settings }
    }
  }

  /// Runs the checks for a turn, or for the project alone. Returns nil after showing the error.
  @discardableResult
  func startChecks(turn: String?) async -> CheckRun? {
    guard let project = reviewProject, let id = selected else { return nil }
    do {
      let run = try await background {
        try $0.startChecks(project: project, conversation: id, turn: turn)
      }
      refreshChecks()
      return run
    } catch {
      self.error = error.localizedDescription
      return nil
    }
  }

  func stopChecks(_ id: String) {
    Task {
      do { try await background { try $0.stopChecks(id) } } catch { self.error = error.localizedDescription }
    }
  }

  /// Puts a failure in the composer, so the user can add to it before sending.
  func handToAgent(_ failure: CheckRun.Step) {
    insertDraft(ProjectCheckRules.fixPrompt(failure), append: true)
  }

  /// Undoes or redoes a turn's files; nil means all of them.
  func revert(_ turn: String, paths: [String]?, redo: Bool) async throws -> TurnRevert {
    let result = try await background { try $0.revert(turn, paths: paths, redo: redo) }
    reload(force: true)
    return result
  }

  var comments: [ReviewComment] {
    get { selected.flatMap { reviewComments[$0] } ?? [] }
    set { if let selected { reviewComments[selected] = newValue.isEmpty ? nil : newValue } }
  }

  /// Moves every comment into the composer as one message.
  func sendCommentsToComposer() {
    guard !comments.isEmpty else { return }
    insertDraft(ReviewComment.message(comments), append: true)
    comments = []
  }
}
