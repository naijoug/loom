import Foundation

/// Content and viewport measurements from one layout pass of a transcript scroll view.
public struct TranscriptMetrics: Equatable, Sendable {
  public let contentHeight: Double
  public let viewportMinY: Double
  public let viewportWidth: Double
  public let viewportHeight: Double

  public var viewportMaxY: Double { viewportMinY + viewportHeight }

  public init(
    contentHeight: Double, viewportMinY: Double, viewportWidth: Double, viewportHeight: Double
  ) {
    self.contentHeight = contentHeight
    self.viewportMinY = viewportMinY
    self.viewportWidth = viewportWidth
    self.viewportHeight = viewportHeight
  }

  public func followsBottom(after previous: Self?, following: Bool, threshold: Double = 48) -> Bool {
    let gap = contentHeight - viewportMaxY
    if gap <= threshold { return true }
    // Growing answers and a shrinking viewport can both increase the gap
    // without the reader having scrolled up.
    guard let previous,
      abs(previous.viewportWidth - viewportWidth) < 0.5,
      abs(previous.viewportHeight - viewportHeight) < 0.5
    else { return following }
    // Lazy rows re-estimate their heights when history reloads; shorter content clamps the
    // offset upward without the reader scrolling, so it must not end following.
    if contentHeight < previous.contentHeight - 0.5 { return following }
    return following && viewportMinY >= previous.viewportMinY
  }
}

/// Per-session saved reading position while the window stays open.
public struct TranscriptAnchor: Equatable, Sendable {
  public var following: Bool
  public var anchorTurnID: String?
  public var anchorFraction: Double?

  public init(following: Bool = true, anchorTurnID: String? = nil, anchorFraction: Double? = nil) {
    self.following = following
    self.anchorTurnID = anchorTurnID
    self.anchorFraction = anchorFraction
  }
}

/// Scroll command produced by `TranscriptAnchorStore`.
public enum TranscriptScrollDirective: Equatable, Sendable {
  case none
  case scrollToBottom
  case scrollToTurn(String, anchorTop: Bool)
}

/// Pure, bounded per-session reading anchor state machine shared by Chat and Research.
/// Remembers whether each session was pinned to bottom or reading an older turn,
/// and stabilizes viewport anchoring when `loadOlder()` prepends historical turns.
public struct TranscriptAnchorStore: Equatable, Sendable {
  private var anchors = [String: TranscriptAnchor]()
  private var order = [String]()
  private var opened = Set<String>()
  private let maxSessions: Int

  private struct PendingPrependAnchor: Equatable, Sendable {
    let session: String
    let turnID: String
    let priorHeight: Double?
  }

  private var activeSession: String?
  private var lastMetrics: TranscriptMetrics?
  private var pendingRestoreSession: String?
  private var pendingPrependAnchor: PendingPrependAnchor?

  public init(maxSessions: Int = 128) {
    self.maxSessions = max(1, maxSessions)
  }

  public var sessionCount: Int { anchors.count }

  public func anchor(for session: String?) -> TranscriptAnchor {
    guard let session else { return TranscriptAnchor() }
    return anchors[session] ?? TranscriptAnchor()
  }

  public func isFollowing(_ session: String?) -> Bool {
    anchor(for: session).following
  }

  /// True once per session: its reader has not seen the content that is loaded now.
  public mutating func firstOpening(_ session: String) -> Bool { opened.insert(session).inserted }

  /// The reader left before the answer was finished, so the next visit counts as a first one.
  public mutating func leftUnfinished(_ session: String) { opened.remove(session) }

  /// Records a session switch without discarding the previous session's anchor.
  @discardableResult
  public mutating func selectSession(
    from old: String?, to new: String?, loadedTurnIDs: [String]
  ) -> TranscriptScrollDirective {
    if old != new {
      lastMetrics = nil
      pendingPrependAnchor = nil
    }
    activeSession = new
    guard let new else {
      pendingRestoreSession = nil
      return .none
    }
    touch(new)
    if loadedTurnIDs.isEmpty {
      pendingRestoreSession = new
      return .none
    }
    pendingRestoreSession = nil
    return restoreDirective(for: new, loadedTurnIDs: loadedTurnIDs)
  }

  /// Handles timeline head changes: `loadOlder()` prepends or initial async load after switch.
  @discardableResult
  public mutating func timelinesChanged(
    session: String?, oldFirstTurnID: String?, newFirstTurnID: String?, loadedTurnIDs: [String]
  ) -> TranscriptScrollDirective {
    guard let session else { return .none }
    activeSession = session
    touch(session)

    // Prepend (`loadOlder`): the previous first turn is still present, now pushed further down.
    if let oldFirstTurnID, newFirstTurnID != oldFirstTurnID, loadedTurnIDs.contains(oldFirstTurnID) {
      var saved = anchors[session] ?? TranscriptAnchor()
      saved.following = false
      saved.anchorTurnID = oldFirstTurnID
      anchors[session] = saved
      pendingRestoreSession = nil
      pendingPrependAnchor = PendingPrependAnchor(
        session: session, turnID: oldFirstTurnID, priorHeight: lastMetrics?.contentHeight)
      return .scrollToTurn(oldFirstTurnID, anchorTop: true)
    }

    // Async history load finished for the selected session.
    if (oldFirstTurnID == nil && newFirstTurnID != nil) || pendingRestoreSession == session {
      guard !loadedTurnIDs.isEmpty else { return .none }
      pendingRestoreSession = nil
      return restoreDirective(for: session, loadedTurnIDs: loadedTurnIDs)
    }

    return .none
  }

  /// Processes a scroll/layout geometry update for the currently visible session.
  @discardableResult
  public mutating func geometryChanged(
    session: String?, metrics: TranscriptMetrics, visibleTurnID: String?, loadedTurnIDs: [String]
  ) -> TranscriptScrollDirective {
    guard let session else { return .none }
    activeSession = session
    touch(session)

    let previous = lastMetrics
    lastMetrics = metrics

    // While waiting for async history restoration after a session switch, do not overwrite
    // the saved reading anchor with transient layout passes.
    if pendingRestoreSession == session {
      guard !loadedTurnIDs.isEmpty else { return .none }
      pendingRestoreSession = nil
      return restoreDirective(for: session, loadedTurnIDs: loadedTurnIDs)
    }

    // Stabilize viewport anchor across layout passes right after `loadOlder()` prepends turns.
    if let prepend = pendingPrependAnchor, prepend.session == session {
      var saved = anchors[session] ?? TranscriptAnchor()
      saved.following = false
      saved.anchorTurnID = prepend.turnID
      anchors[session] = saved
      let heightChanged = prepend.priorHeight.map { abs(metrics.contentHeight - $0) > 1 } ?? true
      if heightChanged {
        pendingPrependAnchor = nil
        return .scrollToTurn(prepend.turnID, anchorTop: true)
      }
      return .none
    }

    var saved = anchors[session] ?? TranscriptAnchor()
    let nextFollowing = metrics.followsBottom(after: previous, following: saved.following)
    saved.following = nextFollowing
    if nextFollowing {
      saved.anchorTurnID = nil
      saved.anchorFraction = nil
    } else {
      if let visibleTurnID, loadedTurnIDs.contains(visibleTurnID) {
        saved.anchorTurnID = visibleTurnID
      } else if saved.anchorTurnID == nil || !loadedTurnIDs.contains(saved.anchorTurnID!) {
        saved.anchorTurnID = Self.estimatedTurnID(metrics: metrics, loadedTurnIDs: loadedTurnIDs)
      }
      let scrollable = max(1, metrics.contentHeight - metrics.viewportHeight)
      saved.anchorFraction = min(1, max(0, metrics.viewportMinY / scrollable))
    }
    anchors[session] = saved

    let resized = previous?.contentHeight != metrics.contentHeight
      || previous?.viewportWidth != metrics.viewportWidth
      || previous?.viewportHeight != metrics.viewportHeight
    if nextFollowing && resized {
      return .scrollToBottom
    }
    return .none
  }

  /// Explicitly pins the session back to the latest message (e.g., user sent or tapped Jump to Latest).
  @discardableResult
  public mutating func jumpToLatest(session: String?) -> TranscriptScrollDirective {
    guard let session else { return .scrollToBottom }
    activeSession = session
    touch(session)
    pendingRestoreSession = nil
    pendingPrependAnchor = nil
    anchors[session] = TranscriptAnchor(following: true, anchorTurnID: nil, anchorFraction: nil)
    return .scrollToBottom
  }

  /// Points the session at one turn, e.g. a search result, instead of its saved position.
  @discardableResult
  public mutating func reveal(
    session: String, turnID: String, loadedTurnIDs: [String]
  ) -> TranscriptScrollDirective {
    guard loadedTurnIDs.contains(turnID) else { return .none }
    activeSession = session
    touch(session)
    pendingRestoreSession = nil
    pendingPrependAnchor = nil
    anchors[session] = TranscriptAnchor(following: false, anchorTurnID: turnID)
    return .scrollToTurn(turnID, anchorTop: true)
  }

  /// Picks the topmost visible turn ID from turn frames expressed in the scroll view's coordinate space.
  public static func topmostVisibleTurnID(
    frames: [String: (minY: Double, maxY: Double)], orderedTurnIDs: [String]
  ) -> String? {
    var bestID: String?
    var bestMinY = Double.greatestFiniteMagnitude
    for id in orderedTurnIDs {
      guard let frame = frames[id], frame.maxY > 12 else { continue }
      if frame.minY < bestMinY {
        bestMinY = frame.minY
        bestID = id
      }
    }
    return bestID
  }

  private func restoreDirective(for session: String, loadedTurnIDs: [String]) -> TranscriptScrollDirective {
    let saved = anchors[session] ?? TranscriptAnchor()
    if saved.following { return .scrollToBottom }
    if let turnID = saved.anchorTurnID, loadedTurnIDs.contains(turnID) {
      return .scrollToTurn(turnID, anchorTop: true)
    }
    if let fraction = saved.anchorFraction, !loadedTurnIDs.isEmpty {
      let index = min(loadedTurnIDs.count - 1, max(0, Int((fraction * Double(loadedTurnIDs.count - 1)).rounded())))
      return .scrollToTurn(loadedTurnIDs[index], anchorTop: true)
    }
    return .none
  }

  private static func estimatedTurnID(metrics: TranscriptMetrics, loadedTurnIDs: [String]) -> String? {
    guard !loadedTurnIDs.isEmpty else { return nil }
    let scrollable = max(1, metrics.contentHeight - metrics.viewportHeight)
    let fraction = min(1, max(0, metrics.viewportMinY / scrollable))
    let index = min(loadedTurnIDs.count - 1, max(0, Int((fraction * Double(loadedTurnIDs.count - 1)).rounded())))
    return loadedTurnIDs[index]
  }

  private mutating func touch(_ session: String) {
    if anchors[session] == nil {
      anchors[session] = TranscriptAnchor()
    }
    if let idx = order.firstIndex(of: session) {
      order.remove(at: idx)
    }
    order.append(session)
    while order.count > maxSessions {
      let evicted = order.removeFirst()
      if evicted != activeSession {
        anchors.removeValue(forKey: evicted)
        opened.remove(evicted)
      }
    }
  }
}
