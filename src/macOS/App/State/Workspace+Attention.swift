import AppKit
import LoomCore
import SwiftUI

/// Approvals and attention: answering tool approvals, conversation statuses from loomd,
/// read marks, and bringing the window to a conversation from a notification.

extension Workspace {
  var currentApprovals: [PermissionRequest] {
    guard let selected, let run = turns.last, run.status == "running" else { return [] }
    return pending.filter { $0.conversation == selected && $0.runID == run.id }
  }

  /// `remember` also allows the same command, or every edit, for the rest of this conversation.
  func answer(_ request: PermissionRequest, allow: Bool, remember: Bool = false) {
    guard currentApprovals.first?.id == request.id else { return }
    answer(approval: request.id.uuidString, allow: allow,
      remember: remember && allow && approveSessionSupported && request.sessionScope != nil)
  }

  /// Answers an approval by ID, from a notification button.
  func answer(approval id: String, allow: Bool, remember: Bool = false) {
    do {
      let result = try db?.answer(id, allow: allow, remember: remember)
      if result == .conflict || result == .expired { error = "此审批已处理或已过期。" }
      approvalRevision += 1
      pending = try db?.pending(client: clientID) ?? []
      AttentionCenter.shared.withdraw(keeping: pending)
      refreshStatuses()
    } catch { self.error = error.localizedDescription }
  }

  /// Brings the window forward on a conversation, from a notification or the menu bar.
  func open(_ id: String, kind target: Kind) {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    if kind != target { change(target) }
    select(id)
  }

  /// The conversation the user is looking at right now, if any.
  var visibleConversation: String? {
    NSApp.isActive && page == .conversations ? selected : nil
  }

  var approvalCount: Int { statuses.values.reduce(0) { $0 + $1.approvals } }

  /// Conversations that want the user, most urgent first.
  var needingAttention: [ConversationStatus] {
    statuses.values.filter { $0.attention != .idle }
      .sorted { ($0.attention, -$0.activity) < ($1.attention, -$1.activity) }
  }

  func refreshStatuses() {
    guard attentionSupported, connected, let db else { return }
    do {
      apply(try db.statuses())
      statusRetry = false
    } catch {
      if !statusRetry { self.error = "会话状态同步失败，正在重试。" }
      statusRetry = true
    }
  }

  func apply(_ list: [ConversationStatus]) {
    let alerts = AttentionAlert.changes(from: statuses, to: list, visible: visibleConversation)
    let latest = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    if latest != statuses { statuses = latest }
    let center = AttentionCenter.shared
    center.workspace = self
    center.badge(approvalCount)
    if statusBaseline, !alerts.isEmpty {
      center.post(alerts, pending: pending)
    }
    statusBaseline = true
    markVisibleRead()
  }

  /// Seeing a finished turn on screen marks it read; a running one stays unread until seen done.
  func markVisibleRead() {
    guard let id = visibleConversation, let s = statuses[id],
      [.unread, .failed].contains(s.attention), let turn = s.lastTurn, let db
    else { return }
    do {
      try db.markRead(id, turn: turn)
      var seen = s
      seen.attention = .idle
      statuses[id] = seen
    } catch { self.error = error.localizedDescription }
  }
}
