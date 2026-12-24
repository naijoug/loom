import AppKit
import LoomCore
import ServiceManagement
import SwiftUI

/// Settings section for versions (App and loomd), updates and the bundled `loom` command-line tool.
struct RuntimeSettings: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject private var updater = Updater.shared
  @State private var installer = CommandLineInstaller.bundled(in: Bundle.main.bundleURL)
  @State private var state = CommandLineInstaller.State.unavailable
  @State private var failure: String?
  @State private var needsLoginItemApproval = false
  @AppStorage(SendKey.defaultsKey) private var sendKey = SendKey.enter.rawValue

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionLabel(text: "输入").padding(.leading, 4)
      row("发送快捷键", detail: "⌘↩ 始终可以发送") {
        Picker("发送快捷键", selection: $sendKey) {
          ForEach(SendKey.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
        }
        .labelsHidden()
        .frame(width: 200, alignment: .trailing)
        .accessibilityIdentifier("send-key")
      }
      .card()
      SectionLabel(text: "版本与命令行").padding(.leading, 4).padding(.top, 10)
      VStack(spacing: 0) {
        row("Loom", detail: "桌面应用") {
          Text(LoomVersion.current.description).font(Typo.mono).foregroundStyle(Palette.text2)
            .textSelection(.enabled)
        }
        divider
        row("更新", detail: updateDetail) { updateAction }
          .accessibilityIdentifier("app-updates")
        divider
        row("后台服务 loomd", detail: runtimeDetail) { runtimeAction }
          .accessibilityIdentifier("runtime-version")
        divider
        if needsLoginItemApproval {
          row("开机后自动运行", detail: "macOS 未允许。Loom 仍可正常使用，但重启电脑后要先打开 Loom，Bot 定时任务才会运行") {
            Button("打开登录项设置") { SMAppService.openSystemSettingsLoginItems() }
              .buttonStyle(.loom(small: true))
              .help("在「允许在后台」中打开 Loom")
          }
          .accessibilityIdentifier("login-item")
          divider
        }
        row("命令行工具 loom", detail: toolDetail) { toolAction }
          .accessibilityIdentifier("cli-install")
      }
      .card()
      if let failure {
        Label(failure, systemImage: "exclamationmark.triangle")
          .font(Typo.caption).foregroundStyle(Palette.warning).padding(.leading, 4)
      } else if state == .installed, !installer.linkDirectoryIsOnPath(workspace.shellPath) {
        Label(
          "终端找不到 loom 时，把 ~/.local/bin 加入 PATH，例如在 ~/.zshrc 加一行 export PATH=\"$HOME/.local/bin:$PATH\"。",
          systemImage: "info.circle"
        )
        .font(Typo.caption).foregroundStyle(Palette.text3).padding(.leading, 4)
        .textSelection(.enabled)
      }
    }
    .onAppear {
      state = installer.state
      refreshLoginItem()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in refreshLoginItem() }
  }

  // MARK: Updates

  private var updateDetail: String {
    if let reason = updater.unavailableReason { return reason }
    let last = updater.lastCheck.map {
      "上次检查：" + $0.formatted(date: .abbreviated, time: .shortened)
    }
    let schedule = updater.automaticChecks ? "每天自动检查，安装前会询问" : "不自动检查"
    return [schedule, last].compactMap { $0 }.joined(separator: " · ")
  }

  @ViewBuilder private var updateAction: some View {
    if updater.isAvailable {
      HStack(spacing: 10) {
        Toggle(
          "自动检查",
          isOn: Binding(get: { updater.automaticChecks }, set: { updater.setAutomaticChecks($0) })
        )
        .toggleStyle(.switch).controlSize(.small)
        Button("检查更新") { updater.check() }
          .buttonStyle(.loom(small: true))
          .disabled(!updater.canCheck)
      }
    }
  }

  // MARK: loomd

  private func refreshLoginItem() {
    Task {
      needsLoginItemApproval = await Task.detached { DaemonClient.needsLoginItemApproval }.value
    }
  }

  private var runtimeDetail: String {
    if let waiting = workspace.runtimeUpgrade {
      let parts = [
        ("turns", "个回合"), ("queued", "条排队"), ("approvals", "个审批"), ("terminals", "个终端"),
        ("checks", "项检查"),
      ].compactMap { key, unit in waiting[key].flatMap { $0 > 0 ? "\($0) \(unit)" : nil } }
      return parts.isEmpty
        ? "正在切换到 \(LoomVersion.current)"
        : "等待 \(parts.joined(separator: "、")) 结束后切换到 \(LoomVersion.current)"
    }
    guard workspace.runtimeInfoLoaded else { return "未连接" }
    guard let version = workspace.runtimeVersion else { return "旧版本，不报告版本号；新功能可能不可用" }
    if version < LoomVersion.current { return "比应用旧，空闲时会切换" }
    return version == LoomVersion.current ? "与应用版本一致" : "比应用新"
  }

  @ViewBuilder private var runtimeAction: some View {
    if let waiting = workspace.runtimeUpgrade, (waiting["terminals"] ?? 0) > 0 {
      Button("关闭终端并切换") { workspace.restartRuntimeNow() }
        .buttonStyle(.loom(small: true))
        .help("终端会被关闭；回合和审批仍会先完成")
    } else if workspace.runtimeInfoLoaded && workspace.runtimeVersion == nil {
      Button("重启后台服务") { workspace.restartLegacyRuntime() }
        .buttonStyle(.loom(small: true))
        .help("没有运行中的回合、审批和终端时才会重启")
    } else if let version = workspace.runtimeVersion {
      Text(version.description).font(Typo.mono).foregroundStyle(Palette.text2)
    }
  }

  // MARK: CLI

  private var toolDetail: String {
    switch state {
    case .unavailable: return "这个版本没有内置命令行工具"
    case .notInstalled: return "链接到 \(display(installer.link))，随应用一起更新"
    case .installed: return "已链接到 \(display(installer.link))"
    case .linkedElsewhere(let target): return "\(display(installer.link)) 指向 \(target)"
    case .occupied: return "\(display(installer.link)) 已被其它文件占用，Loom 不会覆盖"
    }
  }

  @ViewBuilder private var toolAction: some View {
    switch state {
    case .notInstalled:
      Button("安装") { run { try installer.install() } }.buttonStyle(.loom(.primary, small: true))
    case .installed:
      Button("移除") { run { try installer.uninstall() } }.buttonStyle(.loom(.ghost, small: true))
    case .linkedElsewhere:
      Button("改为指向此应用") { run { try installer.install(replacing: true) } }
        .buttonStyle(.loom(small: true))
    case .unavailable, .occupied: EmptyView()
    }
  }

  private func run(_ action: () throws -> Void) {
    do {
      try action()
      failure = nil
    } catch { failure = error.localizedDescription }
    state = installer.state
  }

  private func display(_ url: URL) -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    return url.path.hasPrefix(home + "/") ? "~" + url.path.dropFirst(home.count) : url.path
  }

  // MARK: Layout

  private var divider: some View {
    Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16)
  }

  private func row<Trailing: View>(
    _ title: String, detail: String, @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(Typo.ui).foregroundStyle(Palette.text)
        Text(detail).font(Typo.caption).foregroundStyle(Palette.text3)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      trailing()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }
}
