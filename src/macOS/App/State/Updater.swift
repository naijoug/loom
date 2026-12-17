import AppKit
import Combine
import Sparkle

// In-app updates through Sparkle 2. Release builds carry SUFeedURL and SUPublicEDKey (see
// Packaging/Loom-Info.plist); Debug builds have an empty feed, so the updater never starts and
// they make no update requests. Sparkle checks the feed's and the archive's EdDSA signatures and
// the new app's code signature, asks before installing, then replaces and relaunches the app.
// After the swap, Workspace+Runtime moves loomd over to the bundled one once it is idle.

/// The feed and key from Info.plist; nil when this build has no usable update configuration.
struct UpdateConfiguration: Equatable {
  let feedURL: URL
  let publicKey: String

  init?(info: [String: Any]) {
    guard let feed = info["SUFeedURL"] as? String, let url = URL(string: feed),
      let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
      url.scheme == "https" || (url.scheme == "http" && ["127.0.0.1", "localhost"].contains(host)),
      let key = info["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32
    else { return nil }
    feedURL = url
    publicKey = key
  }
}

/// One Sparkle updater for the app's lifetime.
@MainActor
final class Updater: ObservableObject {
  static let shared = Updater()

  @Published private(set) var canCheck = false
  @Published private(set) var automaticChecks = false
  @Published private(set) var lastCheck: Date?
  private(set) var unavailableReason: String?
  private var controller: SPUStandardUpdaterController?
  private var subscriptions = Set<AnyCancellable>()

  private init(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
    guard UpdateConfiguration(info: info) != nil else {
      unavailableReason = "开发构建不检查更新"
      return
    }
    let controller = SPUStandardUpdaterController(
      startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    do {
      try controller.updater.start()
    } catch {
      unavailableReason = "更新服务启动失败：\(error.localizedDescription)"
      return
    }
    self.controller = controller
    let updater = controller.updater
    updater.publisher(for: \.canCheckForUpdates).receive(on: RunLoop.main)
      .sink { [weak self] in self?.canCheck = $0 }.store(in: &subscriptions)
    updater.publisher(for: \.automaticallyChecksForUpdates).receive(on: RunLoop.main)
      .sink { [weak self] in self?.automaticChecks = $0 }.store(in: &subscriptions)
    updater.publisher(for: \.lastUpdateCheckDate).receive(on: RunLoop.main)
      .sink { [weak self] in self?.lastCheck = $0 }.store(in: &subscriptions)
  }

  var isAvailable: Bool { controller != nil }

  func check() {
    guard canCheck, let controller else { return }
    NSApplication.shared.activate(ignoringOtherApps: true)
    controller.checkForUpdates(nil)
  }

  func setAutomaticChecks(_ enabled: Bool) {
    controller?.updater.automaticallyChecksForUpdates = enabled
  }
}
