import LoomCore
import SwiftUI

/// Managing the conversation list: rename, pin, archive, delete, full-text search, and opening
/// a search result at the matching turn. loomd without `conversationManage` hides all of it.

extension Workspace {
  /// Runs one change in loomd, then refreshes the list.
  private func manage(_ work: @escaping @Sendable (DaemonClient) throws -> Void) {
    guard manageSupported, let db else { return }
    Task {
      do {
        try await Task.detached(priority: .userInitiated) { try work(db) }.value
        reload()
      } catch { self.error = error.localizedDescription }
    }
  }

  func rename(_ item: Conversation, to title: String) {
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name != item.title else { return }
    manage { try $0.rename(item.id, title: name) }
  }

  func pin(_ item: Conversation, _ on: Bool) {
    manage { try $0.mark(item.id, pinned: on) }
  }

  func archive(_ item: Conversation, _ on: Bool) {
    manage { try $0.mark(item.id, archived: on) }
  }

  /// Permanent; the caller has confirmed it.
  func delete(_ item: Conversation) {
    guard manageSupported, let db else { return }
    Task {
      do {
        try await Task.detached(priority: .userInitiated) { try db.delete(conversation: item.id) }.value
        matches?.removeAll { $0.conversation == item.id }
        forget(item.id)
        reload()
      } catch { self.error = error.localizedDescription }
    }
  }

  /// Bot conversations are managed from the Bot page.
  func canManage(_ item: Conversation) -> Bool {
    manageSupported && bot(for: item.id) == nil
  }

  // MARK: Search

  /// Searches Chat and Research together, a moment after typing stops.
  func search(_ query: String) {
    searchTask?.cancel()
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard manageSupported, !text.isEmpty, let db else {
      matches = nil
      return
    }
    searchTask = Task {
      try? await Task.sleep(for: .milliseconds(180))
      guard !Task.isCancelled else { return }
      do {
        let found = try await Task.detached(priority: .userInitiated) { try db.search(text) }.value
        guard !Task.isCancelled else { return }
        let bots = botConversationIDs
        matches = found.filter { !bots.contains($0.conversation) }
      } catch {
        if !Task.isCancelled { self.error = error.localizedDescription }
      }
    }
  }

  /// Opens a search result, scrolled to the turn that matched.
  func open(_ match: ConversationMatch) {
    if kind != match.kind { change(match.kind) }
    select(match.conversation)
    guard let turn = match.turn else { return }
    revealTask?.cancel()
    revealedTurn = nil
    let id = match.conversation
    revealTask = Task {
      for _ in 0..<100 where loadedConversation != id {
        try? await Task.sleep(for: .milliseconds(50))
        guard !Task.isCancelled, selected == id else { return }
      }
      while !turns.contains(where: { $0.id == turn }) {
        guard await loadOlderPage(), !Task.isCancelled, selected == id else { return }
      }
      // The transcript lays out once before it can scroll to a turn.
      try? await Task.sleep(for: .milliseconds(80))
      guard !Task.isCancelled, selected == id else { return }
      revealedTurn = turn
      try? await Task.sleep(for: .seconds(2))
      if !Task.isCancelled { revealedTurn = nil }
    }
  }
}
