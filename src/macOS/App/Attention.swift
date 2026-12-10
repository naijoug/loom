import AppKit
import LoomCore
import UserNotifications

/// User choices for what Loom announces outside the window.
enum AttentionSettings {
  static let approval = "notify.approval"
  static let finished = "notify.finished"
  static let failed = "notify.failed"
  /// Menu bar extra: "always", "active" (only while something needs the user) or "off".
  static let menuBar = "menuBar"

  static func register() {
    UserDefaults.standard.register(defaults: [
      approval: true, finished: false, failed: true, menuBar: "active",
    ])
  }
}

/// Turns status changes into system notifications and the Dock badge, and routes
/// notification clicks and approval buttons back to the workspace.
@MainActor final class AttentionCenter: NSObject, UNUserNotificationCenterDelegate {
  static let shared = AttentionCenter()
  weak var workspace: Workspace?
  private var authorization: Bool?
  private var categoriesInstalled = false

  /// Installs the delegate before launch finishes, so a click that launched Loom is delivered.
  func install() {
    UNUserNotificationCenter.current().delegate = self
  }

  func badge(_ approvals: Int) {
    NSApp?.dockTile.badgeLabel = approvals > 0 ? String(approvals) : nil
  }

  func post(_ alerts: [AttentionAlert], pending: [PermissionRequest]) {
    let defaults = UserDefaults.standard
    let wanted = alerts.filter {
      switch $0 {
      case .approval: return defaults.bool(forKey: AttentionSettings.approval)
      case .finished: return defaults.bool(forKey: AttentionSettings.finished)
      case .failed: return defaults.bool(forKey: AttentionSettings.failed)
      }
    }
    guard !wanted.isEmpty else { return }
    Task {
      guard await authorize() else { return }
      for alert in wanted { deliver(alert, pending: pending) }
    }
  }

  /// Approval notifications whose request was answered elsewhere are withdrawn.
  func withdraw(keeping pending: [PermissionRequest]) {
    let live = Set(pending.map { "approval-" + $0.id.uuidString })
    let center = UNUserNotificationCenter.current()
    center.getDeliveredNotifications { delivered in
      let stale = delivered.map(\.request.identifier).filter {
        $0.hasPrefix("approval-") && !live.contains($0)
      }
      if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }
    }
  }

  /// Asks macOS again, for a settings toggle the user just turned on.
  func requestPermission() async {
    authorization = nil
    _ = await authorize()
  }

  private func authorize() async -> Bool {
    if let authorization { return authorization }
    let center = UNUserNotificationCenter.current()
    if !categoriesInstalled {
      categoriesInstalled = true
      let allow = UNNotificationAction(identifier: "allow", title: "允许")
      let deny = UNNotificationAction(identifier: "deny", title: "拒绝", options: .destructive)
      center.setNotificationCategories([
        UNNotificationCategory(identifier: "approval", actions: [allow, deny], intentIdentifiers: [])
      ])
    }
    let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    authorization = granted
    return granted
  }

  /// Whether macOS lets Loom show notifications; nil until it has been asked.
  static func systemPermission() async -> UNAuthorizationStatus {
    await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
  }

  private func deliver(_ alert: AttentionAlert, pending: [PermissionRequest]) {
    let s = alert.status
    let content = UNMutableNotificationContent()
    let name = s.title.isEmpty ? "未命名对话" : s.title
    // Only identifiers travel with the notification; questions and commands stay in Loom.
    content.userInfo = ["conversation": s.id, "kind": s.kind.rawValue]
    let identifier: String
    switch alert {
    case .approval:
      guard let request = pending.last(where: { $0.conversation == s.id }) else { return }
      content.title = "需要审批 · \(request.agent.name)"
      content.subtitle = name
      content.body = request.tool
      content.categoryIdentifier = "approval"
      content.userInfo["approval"] = request.id.uuidString
      content.sound = .default
      identifier = "approval-" + request.id.uuidString
    case .finished:
      content.title = "已完成"
      content.body = name
      identifier = "turn-" + (s.lastTurn ?? s.id)
    case .failed:
      content.title = "回合失败"
      content.subtitle = name
      content.body = s.detail.isEmpty ? (s.lastStatus ?? "") : s.detail
      content.sound = .default
      identifier = "turn-" + (s.lastTurn ?? s.id)
    }
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .list, .sound]
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    let info = response.notification.request.content.userInfo
    let action = response.actionIdentifier
    guard let conversation = info["conversation"] as? String,
      let kind = (info["kind"] as? String).flatMap(Kind.init(rawValue:))
    else { return }
    let approval = info["approval"] as? String
    await MainActor.run {
      guard let workspace = self.workspace else { return }
      if let approval, action == "allow" || action == "deny" {
        workspace.answer(approval: approval, allow: action == "allow")
      } else {
        workspace.open(conversation, kind: kind)
      }
    }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationWillFinishLaunching(_ notification: Notification) {
    AttentionSettings.register()
    MainActor.assumeIsolated { AttentionCenter.shared.install() }
  }
}
