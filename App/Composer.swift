import LoomCore
import SwiftUI

/// Message input with project/agent/model choices for new conversations and
/// an inline confirmation for turns that may edit the project.
struct Composer: View {
  @ObservedObject var workspace: Workspace
  @State private var confirming = false
  @FocusState private var focused: Bool
  private var isACP: Bool { workspace.selectedAgent?.agent.isCustomACP == true }
  private var running: Bool { workspace.turns.last?.status == "running" }
  private var canSend: Bool {
    !(workspace.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      || (workspace.selected == nil && workspace.kind == .chat && workspace.project == nil)
      || (isACP && !workspace.writeAccess)
      || workspace.selectedAgent?.available != true
      || workspace.selected.map(workspace.active.contains) == true)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if workspace.selected == nil { options }
      if confirming { confirmation }
      VStack(alignment: .leading, spacing: 6) {
        editor
        HStack(spacing: 10) {
          access
          Spacer(minLength: 8)
          Text("⌘↩ 发送").font(.caption2).foregroundStyle(.tertiary)
          if running { stopButton } else { sendButton }
        }
      }
      .padding(.horizontal, 12)
      .padding(.top, 10)
      .padding(.bottom, 10)
      .background(
        Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: Theme.cardCorner)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(
          focused ? Color.accentColor.opacity(0.55) : Theme.hairline, lineWidth: focused ? 1.5 : 1)
      )
      .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
    .onChange(of: workspace.selected) { _, _ in confirming = false }
    .onChange(of: workspace.writeAccess) { _, allowed in if !allowed { confirming = false } }
  }

  private var editor: some View {
    ZStack(alignment: .topLeading) {
      // The hidden copy sizes the editor to its content between the frame limits.
      Text(workspace.draft.isEmpty ? " " : workspace.draft + " ")
        .font(.body)
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(0)
        .accessibilityHidden(true)
      if workspace.draft.isEmpty {
        Text(placeholder)
          .font(.body)
          .foregroundStyle(.tertiary)
          .padding(.horizontal, 5)
          .padding(.vertical, 1)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
      TextEditor(text: $workspace.draft)
        .font(.body)
        .scrollContentBackground(.hidden)
        .focused($focused)
        .accessibilityLabel("Message")
    }
    .frame(minHeight: 40, maxHeight: 200)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var placeholder: String {
    let name = workspace.selectedAgent?.agent.name ?? "Agent"
    return workspace.kind == .chat ? "给 \(name) 发消息…" : "向 \(name) 提出研究问题…"
  }

  /// Permission modes the selected agent supports. Editing applies to the next
  /// message only and resets after it is sent.
  private var readTitle: String { isACP ? "未授权" : "只读" }
  private var writeTitle: String {
    if isACP { return "Agent 自身权限" }
    return workspace.selectedAgent?.toolApprovals == true ? "可编辑 · 逐项审批" : "可编辑 · 本回合授权"
  }
  @ViewBuilder private var access: some View {
    if workspace.kind == .chat {
      Menu {
        Picker("权限模式", selection: $workspace.writeAccess) {
          Label(readTitle, systemImage: isACP ? "lock.slash" : "lock").tag(false)
          Label(writeTitle, systemImage: "pencil").tag(true)
        }
        .pickerStyle(.inline)
        .labelsHidden()
        Divider()
        Text(
          isACP
            ? "ACP 程序使用自身的本机工具权限，每条消息发送前需授权。"
            : "可编辑只对下一条消息生效，发送后恢复只读。")
      } label: {
        Label(
          workspace.writeAccess ? writeTitle : readTitle,
          systemImage: workspace.writeAccess ? "pencil" : (isACP ? "lock.slash" : "lock"))
      }
      .menuStyle(.borderlessButton)
      .fixedSize()
      .modifier(Pill(tint: workspace.writeAccess ? .orange : nil))
      .help("权限模式")
      .accessibilityIdentifier("turn-write")
    } else {
      MetaChip(text: "只读", symbol: "lock")
    }
  }

  private var sendButton: some View {
    Button {
      if workspace.writeAccess { confirming = true } else { workspace.send() }
    } label: {
      Image(systemName: "arrow.up")
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 28, height: 28)
        .background(Circle().fill(canSend ? Color.accentColor : Color.secondary.opacity(0.35)))
    }
    .buttonStyle(.plain)
    .keyboardShortcut(.return, modifiers: .command)
    .disabled(!canSend)
    .help("发送（⌘↩）")
    .accessibilityLabel("发送")
    .accessibilityIdentifier("send")
  }

  private var stopButton: some View {
    Button {
      workspace.stop()
    } label: {
      Image(systemName: "stop.fill")
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 28, height: 28)
        .background(Circle().fill(Color.primary.opacity(0.75)))
    }
    .buttonStyle(.plain)
    .keyboardShortcut(".", modifiers: .command)
    .help("停止（⌘.）")
    .accessibilityLabel("停止")
    .accessibilityIdentifier("stop")
  }

  private var confirmation: some View {
    HStack(spacing: 10) {
      Image(systemName: "exclamationmark.shield.fill").foregroundStyle(.orange)
      Text(
        isACP
          ? "此 ACP 程序将使用自身的本机工具权限处理这条消息。"
          : "\(workspace.selectedAgent?.agent.name ?? "Agent") 处理这条消息时可以修改项目文件\(workspace.selectedAgent?.toolApprovals == true ? "，每次操作会单独请求审批" : "")。"
      )
      .font(.callout)
      .layoutPriority(1)
      Spacer(minLength: 8)
      Button("取消") { confirming = false }
      Button("确认发送") {
        confirming = false
        workspace.send()
        workspace.writeAccess = false
      }
      .buttonStyle(.borderedProminent)
      .accessibilityIdentifier("turn-confirm")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Color.orange.opacity(0.3), lineWidth: 0.5)
    )
  }

  /// Project, agent and model for a conversation that has not started yet.
  private var options: some View {
    HStack(spacing: 8) {
      Menu {
        Picker("项目", selection: $workspace.project) {
          if workspace.kind == .research { Text("无项目").tag(String?.none) }
          ForEach(workspace.projects) { Text($0.name).tag(Optional($0.id)) }
        }
        .pickerStyle(.inline)
        .labelsHidden()
        Divider()
        Button("打开项目文件夹…") { workspace.addProject() }
      } label: {
        Label(
          workspace.projectName ?? (workspace.kind == .research ? "无项目" : "选择项目"),
          systemImage: "folder")
      }
      .menuStyle(.borderlessButton)
      .fixedSize()
      .modifier(Pill())
      .accessibilityIdentifier("composer-project")
      if !workspace.composers.isEmpty {
        Menu {
          Picker("Agent", selection: $workspace.agent) {
            ForEach(workspace.composers) { Text($0.agent.name).tag($0.agent) }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        } label: {
          Label(workspace.selectedAgent?.agent.name ?? "Agent", systemImage: workspace.agent.symbol)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .modifier(Pill())
        .accessibilityIdentifier("composer-agent")
        .onChange(of: workspace.agent) { _, _ in workspace.model = "" }
        HStack(spacing: 5) {
          Image(systemName: "cpu").foregroundStyle(.secondary).imageScale(.small)
          TextField(workspace.selectedAgent?.model ?? "默认模型", text: $workspace.model)
            .textFieldStyle(.plain)
            .frame(width: 140)
            .accessibilityLabel("模型")
        }
        .modifier(Pill())
      }
      Spacer(minLength: 0)
    }
  }
}

private struct Pill: ViewModifier {
  var tint: Color? = nil
  func body(content: Content) -> some View {
    content
      .font(.callout)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(tint.map { $0.opacity(0.14) } ?? Theme.fill, in: Capsule())
      .overlay(Capsule().strokeBorder(tint.map { $0.opacity(0.4) } ?? Theme.hairline, lineWidth: 0.5))
  }
}
