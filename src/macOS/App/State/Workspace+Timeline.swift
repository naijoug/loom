import AppKit
import LoomCore
import SwiftUI

/// Transcript loading for the selected conversation: paged history, following a running
/// turn's live timeline, and recovery after a dropped stream.

extension Workspace {
  func resetHistory() {
    historyGeneration += 1
    historyTask?.cancel()
    historyTask = nil
    followTask?.cancel()
    followTask = nil
    followingRun = nil
    loadedConversation = nil
    olderBoundary = nil
    earlierMetrics = nil
    loadingOlder = false
    recoveringTimeline = false
    timelines = []
    checkRuns = []
    checksTask?.cancel()
    queueTask?.cancel()
    queueTask = nil
    queuedTurns = []
  }

  func followSelection() {
    followTask?.cancel()
    followingRun = nil
    guard let tail = timelines.last, tail.turn.status == "running", let db else { return }
    let run = tail.turn.id
    let generation = historyGeneration
    let rich = timelineSupported
    let conversation = selected
    legacyCursor = 0
    followingRun = run
    followTask = Task.detached { [weak self] in
      do {
        if rich {
          try await db.followTimeline(tail) { [weak self] update in
            await self?.receive(update, generation: generation)
          }
        } else {
          // An older daemon can only supply labels and plain history.
          var cursor = 0
          try db.follow(run, tick: { try Task.checkCancellation() }, onPage: { [weak self] in
            guard !Task.isCancelled, let id = conversation,
              let page = try? db.history(id), page.last?.id == run else { return }
            let seq = cursor
            Task { @MainActor in
              guard let self, self.historyGeneration == generation, self.followingRun == run,
                seq > self.legacyCursor else { return }
              self.legacyCursor = seq
              self.timelines = page.map(TurnSnapshot.init(legacy:))
            }
          }) { cursor = $0.seq }
          if !Task.isCancelled { await self?.recoverHistory(generation, delay: false) }
        }
      } catch {
        if !Task.isCancelled { await self?.recoverHistory(generation, delay: true) }
      }
    }
  }

  func receive(_ update: TurnSnapshot, generation: Int) {
    guard historyGeneration == generation, followingRun == update.turn.id,
      timelines.last?.turn.id == update.turn.id else { return }
    timelines[timelines.count - 1] = update
    if update.turn.status != "running" {
      followingRun = nil
      revision = ""
      refreshQueue()
    }
  }

  func recoverHistory(_ generation: Int, delay: Bool) async {
    guard historyGeneration == generation else { return }
    recoveringTimeline = delay
    if delay { try? await Task.sleep(for: .milliseconds(750)) }
    guard !Task.isCancelled, historyGeneration == generation else { return }
    followingRun = nil
    revision = ""
    loadHistory()
  }

  func loadOlder() {
    Task { await loadOlderPage() }
  }

  /// Prepends one older page; false when nothing was added.
  @discardableResult
  func loadOlderPage() async -> Bool {
    guard !loadingOlder, let before = olderBoundary, let id = selected, let db else { return false }
    let generation = historyGeneration
    loadingOlder = true
    defer { if generation == historyGeneration { loadingOlder = false } }
    do {
      let page = try await Task.detached { try db.recent(id, before: before) }.value
      guard generation == historyGeneration, selected == id, olderBoundary == before else { return false }
      timelines.insert(contentsOf: page.snapshots, at: 0)
      earlierMetrics = page.earlier
      olderBoundary = page.older
      return true
    } catch {
      if generation == historyGeneration { self.error = error.localizedDescription }
      return false
    }
  }

  func loadHistory() {
    guard let id = selected, let db else { return }
    historyGeneration += 1
    let generation = historyGeneration
    historyTask?.cancel()
    followTask?.cancel()
    followingRun = nil
    loadingOlder = false
    let rich = timelineSupported
    let paginate = kind == .chat
    historyTask = Task {
      do {
        let (snapshots, older, earlier) = try await Task.detached {
          () throws -> ([TurnSnapshot], String?, TurnMetrics?) in
          guard rich else { return (try db.history(id).map(TurnSnapshot.init(legacy:)), nil, nil) }
          var page = try db.recent(id)
          var result = page.snapshots
          // Research citation numbers depend on preceding reports.
          while !paginate, let before = page.older {
            page = try db.recent(id, before: before)
            result.insert(contentsOf: page.snapshots, at: 0)
          }
          return (result, page.older, page.earlier)
        }.value
        guard !Task.isCancelled, selected == id, generation == historyGeneration else { return }
        if loadedConversation == id, let first = snapshots.first,
          let index = timelines.firstIndex(where: { $0.turn.id == first.turn.id }), index > 0 {
          timelines.replaceSubrange(index..., with: snapshots)
        } else {
          timelines = snapshots
          olderBoundary = older
          earlierMetrics = earlier
        }
        loadedConversation = id
        historyTask = nil
        recoveringTimeline = false
        followSelection()
        // A CLI start during the initial fetch can race the polling revision.
        if let status = statuses[id], status.lastTurn != snapshots.last?.turn.id {
          revision = ""
        }
      } catch {
        guard generation == historyGeneration else { return }
        historyTask = nil
        recoveringTimeline = true
        revision = ""
        self.error = error.localizedDescription
      }
    }
  }
}
