import AppKit
import LoomCore
import SwiftUI

/// Sending work to loomd: new turns, retries, stop, and the daemon-hosted next-turn queue
/// (enqueue, edit, cancel, resume). Restores the draft when a send fails.

extension Workspace {
  func insertDraft(_ text: String, append: Bool, recovering: Bool = false) {
    if recovering {
      guard unsentMessage == text else { return }
      unsent[draftKey]?.removeFirst()
    }
    var text = text
    if kind == .research {
      let parsed = ResearchBrief.parse(text)
      text = parsed.question
      if parsed.brief != ResearchBrief() { brief = parsed.brief }
    }
    draft = append && !draft.isEmpty ? draft + "\n\n" + text : text
    focusRequest += 1
  }

  func stop(_ runID: String? = nil) {
    guard let run = runID ?? turns.last.flatMap({ $0.status == "running" ? $0.id : nil }) else {
      return
    }
    do {
      try db?.stop(run)
      refreshQueue()
    } catch { self.error = error.localizedDescription }
  }

  /// The running Loom Agent turn can take this message before its next model request.
  var canSteer: Bool {
    steerSupported && item?.agent == .loom && item?.kind == .chat
      && turns.last?.status == "running"
  }

  /// Send the draft into the running turn (pi's steering). If the turn already ended, the
  /// draft goes to the next-turn queue instead, so nothing typed is lost.
  func steer() {
    guard canSteer, let db, let run = turns.last?.id else { return }
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    let saved = draft
    draft = ""
    Task {
      do {
        try await Task.detached(priority: .userInitiated) { try db.steer(run, text: text) }.value
      } catch {
        draft = saved
        if chatQueueSupported { enqueue() } else { self.error = error.localizedDescription }
      }
    }
  }

  func refreshQueue() {
    guard chatQueueSupported, let id = selected, let db else {
      if !queuedTurns.isEmpty { queuedTurns = [] }
      return
    }
    queueTask?.cancel()
    queueTask = Task {
      do {
        let items = try await Task.detached { try db.queuedTurns(id) }.value
        guard !Task.isCancelled, selected == id else { return }
        if items != queuedTurns { queuedTurns = items }
      } catch {
        // Keep last known queue on transient poll failure; revision retry will reconcile.
      }
    }
  }

  func enqueue() {
    guard chatQueueSupported, let db, let id = selected, let c = item else { return }
    let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !typed.isEmpty else { return }
    let question = briefed(typed)
    let change = modelChanges[id]
    if change != nil, !canPickChatModel {
      self.error = "后台暂不支持切换模型，请撤销选择后再排队。"
      return
    }
    let mode = c.kind == .chat ? access(for: c.agent) : AccessMode.read
    let oldKey = draftKey
    let submittedDraft = drafts[oldKey]
    let editAtSubmission = draftEdits[id, default: 0]
    drafts[oldKey] = ""
    Task {
      do {
        _ = try await readySettings(c.agent)
        let queued = try await Task.detached(priority: .userInitiated) {
          try db.enqueueTurn(
            id, question: question, access: mode, modelChange: change, interactive: true)
        }.value
        if change != nil { modelChanges[id] = nil }
        if selected == id, !queuedTurns.contains(where: { $0.id == queued.id }) {
          queuedTurns.append(queued)
        }
        refreshQueue()
      } catch {
        self.error = error.localizedDescription
        if let submittedDraft {
          if draftEdits[id, default: 0] == editAtSubmission, drafts[id, default: ""].isEmpty {
            drafts[id] = submittedDraft
          } else {
            unsent[id, default: []].append(submittedDraft)
          }
        }
      }
    }
  }

  func updateQueuedTurn(_ item: QueuedTurn, question: String, resume: Bool = false) {
    guard chatQueueSupported, let db else { return }
    let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    Task {
      do {
        let updated = try await Task.detached(priority: .userInitiated) {
          try db.updateQueuedTurn(
            item.id, question: trimmed, resume: resume, interactive: true)
        }.value
        if let idx = queuedTurns.firstIndex(where: { $0.id == updated.id }) {
          queuedTurns[idx] = updated
        }
        refreshQueue()
        if resume { reload(force: selected == updated.conversation) }
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  func cancelQueuedTurn(_ item: QueuedTurn, recallToDraft: Bool = false) {
    guard chatQueueSupported, let db else { return }
    Task {
      do {
        let removed = try await Task.detached(priority: .userInitiated) {
          try db.cancelQueuedTurn(item.id)
        }.value
        queuedTurns.removeAll { $0.id == removed.id }
        if recallToDraft {
          insertDraft(removed.question, append: !draft.isEmpty)
        }
        refreshQueue()
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  func resumeQueue() {
    guard chatQueueSupported, let db, let id = selected else { return }
    Task {
      do {
        let items = try await Task.detached(priority: .userInitiated) {
          try db.resumeQueue(id, interactive: true)
        }.value
        if selected == id { queuedTurns = items }
        reload(force: selected == id)
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  /// `text` sends that instead of the draft, which stays as it is.
  func send(retry: Turn? = nil, text: String? = nil) {
    guard let db else { return }
    let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard retry != nil || text != nil || !typed.isEmpty else { return }
    let question = retry?.question ?? text ?? briefed(typed)
    let fromDraft = retry == nil && text == nil
    do {
      let oldKey = draftKey
      guard selected == nil || item != nil else { throw LoomError("请重新选择要继续的会话。") }
      if let retry {
        guard let selected, !active.contains(selected), turns.last?.id == retry.id,
          kind == .research || chatRetrySupported else { return }
      }
      let creating = selected == nil
      let c =
        try item
        ?? db.create(kind, project: project, agent: agent, model: model.isEmpty ? nil : model)
      let id = c.id
      guard !active.contains(id) else { return }
      let change = modelChanges[id]
      if change != nil, !canPickChatModel {
        throw LoomError("后台暂不支持切换模型，请撤销选择后再发送。")
      }
      let mode = c.kind == .chat ? access(for: c.agent) : AccessMode.read
      active.insert(id)
      starting[id] = question
      let submittedDraft = drafts[oldKey]
      let editAtSubmission = draftEdits[id, default: 0]
      if fromDraft {
        drafts[oldKey] = ""
        // Kept under the conversation until the send succeeds, in case the draft comes back.
        let used = briefs.removeValue(forKey: oldKey)
        if kind == .research { briefs[id] = used }
      }
      if creating {
        resetHistory()
        rememberAgent(c.agent)
        if fromDraft, let task = taskDrafts.removeValue(forKey: oldKey) { linkTask(task, conversation: id) }
      }
      selected = id
      if creating {
        if c.kind == .chat { access = mode }
        newAccess = .ask
      }
      reload()
      Task {
        do {
          _ = try await readySettings(c.agent)
          _ = try await Task.detached(priority: .userInitiated) {
            try db.start(
              id, question: question, access: mode, interactive: true, retryOf: retry?.id,
              modelChange: change)
          }.value
          if change != nil { modelChanges[id] = nil }
          if fromDraft { briefs[id] = nil }
        } catch {
          self.error = error.localizedDescription
          if fromDraft, let submittedDraft {
            if draftEdits[id, default: 0] == editAtSubmission, drafts[id, default: ""].isEmpty {
              drafts[id] = submittedDraft
            } else {
              unsent[id, default: []].append(submittedDraft)
            }
          }
        }
        active.remove(id)
        starting[id] = nil
        reload(force: selected == id)
      }
    } catch { self.error = error.localizedDescription }
  }
}
