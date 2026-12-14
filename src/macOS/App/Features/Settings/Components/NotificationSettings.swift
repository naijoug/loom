import AppKit
import LoomCore
import SwiftUI
import UserNotifications

/// Settings section for system notifications and the menu bar item.

/// Settings section for system notifications and the menu bar extra.
struct NotificationSettings: View {
  @AppStorage(AttentionSettings.approval) private var approval = true
  @AppStorage(AttentionSettings.finished) private var finished = false
  @AppStorage(AttentionSettings.failed) private var failed = true
  @AppStorage(AttentionSettings.menuBar) private var menuBar = "active"
  @State private var permission = UNAuthorizationStatus.notDetermined

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionLabel(text: "通知").padding(.leading, 4).padding(.top, 10)
      VStack(spacing: 0) {
        row("需要审批时", detail: "可直接在通知里允许或拒绝", isOn: $approval, id: "notify-approval")
        divider
        row("回合完成时", detail: "只通知没在看的对话", isOn: $finished, id: "notify-finished")
        divider
        row("回合失败时", detail: "失败、超时或中断", isOn: $failed, id: "notify-failed")
        divider
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("菜单栏图标").font(Typo.ui).foregroundStyle(Palette.text)
            Text("列出等待处理的对话").font(Typo.caption).foregroundStyle(Palette.text3)
          }
          Spacer()
          Picker("菜单栏图标", selection: $menuBar) {
            Text("始终显示").tag("always")
            Text("有待处理时").tag("active")
            Text("不显示").tag("off")
          }
          .labelsHidden()
          .fixedSize()
          .accessibilityIdentifier("menubar-mode")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
      }
      .card()
      HStack(spacing: 6) {
        Image(systemName: permission == .denied ? "exclamationmark.triangle" : "info.circle")
        Text(
          permission == .denied
            ? "系统设置里已关闭 Loom 的通知。可在「系统设置 › 通知」中重新打开。"
            : "通知由 Loom 窗口发出，退出 Loom 后不再提醒；后台任务仍会继续。")
      }
      .font(Typo.caption)
      .foregroundStyle(permission == .denied ? Palette.warning : Palette.text3)
      .padding(.leading, 4)
      if permission == .denied {
        Button("打开系统设置") {
          NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        }
        .buttonStyle(.loom(small: true))
        .padding(.leading, 4)
      }
    }
    .task { permission = await AttentionCenter.systemPermission() }
  }

  private var divider: some View {
    Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16)
  }

  private func row(_ title: String, detail: String, isOn: Binding<Bool>, id: String) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(Typo.ui).foregroundStyle(Palette.text)
        Text(detail).font(Typo.caption).foregroundStyle(Palette.text3)
      }
      Spacer()
      Toggle(title, isOn: isOn)
        .toggleStyle(.switch).controlSize(.small).labelsHidden()
        .accessibilityIdentifier(id)
        .onChange(of: isOn.wrappedValue) { _, on in
          guard on else { return }
          Task {
            await AttentionCenter.shared.requestPermission()
            permission = await AttentionCenter.systemPermission()
          }
        }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }
}
