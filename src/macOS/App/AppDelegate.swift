import AppKit
import LoomCore
import UserNotifications

// App lifecycle hook: at launch, registers notification setting defaults and installs
// AttentionCenter as the notification delegate.

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationWillFinishLaunching(_ notification: Notification) {
    AttentionSettings.register()
    MainActor.assumeIsolated { AttentionCenter.shared.install() }
  }
}
