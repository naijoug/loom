import AppKit
import LoomCore
import SwiftUI
import UserNotifications

/// The dot or motion a sidebar row or menu row shows for a conversation's state.
struct AttentionIndicator: View {
  let attention: Attention
  var tint: Color = Palette.accent
  var body: some View {
    Group {
      switch attention {
      case .approval:
        Image(systemName: "hand.raised.fill").font(.system(size: 9.5, weight: .semibold))
          .foregroundStyle(Palette.warning)
      case .failed:
        Image(systemName: "exclamationmark.circle.fill").font(.system(size: 10.5))
          .foregroundStyle(Palette.danger)
      case .running: RunningDots(tint: tint, size: 3.5)
      case .unread: Circle().fill(Palette.accent).frame(width: 7, height: 7)
      case .idle: EmptyView()
      }
    }
    .accessibilityLabel(attention.label)
  }
}

extension Attention {
  var label: String {
    switch self {
    case .approval: return "等待审批"
    case .failed: return "失败"
    case .running: return "运行中"
    case .unread: return "未读"
    case .idle: return ""
    }
  }
}

/// Menu bar panel: conversations that want the user, and the approvals waiting.
struct MenuBarPanel: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    let waiting = workspace.needingAttention
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("Loom").font(Typo.uiMedium)
        Spacer()
        if workspace.approvalCount > 0 {
          Text("\(workspace.approvalCount) 个审批").font(Typo.caption).foregroundStyle(Palette.warning)
        }
      }
      .padding(.horizontal, 8)
      .padding(.top, 4)
      if waiting.isEmpty {
        Text("没有需要处理的对话").font(Typo.caption).foregroundStyle(Palette.text3)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
      }
      ForEach(waiting) { s in
        Button {
          workspace.open(s.id, kind: s.kind)
        } label: {
          HStack(spacing: 8) {
            AttentionIndicator(attention: s.attention).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
              Text(s.title.isEmpty ? "未命名" : s.title).lineLimit(1)
              Text(s.kind == .chat ? "Chat · \(s.attention.label)" : "Research · \(s.attention.label)")
                .font(Typo.caption).foregroundStyle(Palette.text3)
            }
            Spacer(minLength: 0)
          }
        }
        .buttonStyle(RowButtonStyle(selected: false))
        .accessibilityIdentifier("menubar-" + s.id)
        ForEach(workspace.pending.filter { $0.conversation == s.id }, id: \.id) { request in
          HStack(spacing: 6) {
            Text("\(request.tool) · \(request.detail)")
              .font(Typo.monoSmall).foregroundStyle(Palette.text2)
              .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            Button("拒绝") { workspace.answer(approval: request.id.uuidString, allow: false) }
              .buttonStyle(.loom(.ghost, small: true))
            Button("允许") { workspace.answer(approval: request.id.uuidString, allow: true) }
              .buttonStyle(.loom(.primary, small: true))
              .accessibilityIdentifier("menubar-allow-" + request.id.uuidString)
          }
          .padding(.leading, 30)
          .padding(.trailing, 8)
          .padding(.bottom, 4)
        }
      }
      Divider().padding(.vertical, 2)
      Button("打开 Loom") {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
      }
      .buttonStyle(RowButtonStyle(selected: false))
    }
    .font(Typo.ui)
    .padding(6)
    .frame(width: 300)
  }
}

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
