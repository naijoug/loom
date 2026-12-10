import LoomCore
import SwiftUI

/// Message input. A new conversation also chooses project, agent and model here; every
/// chat picks a permission mode the agent supports. Editing turns get one inline confirmation.
struct Composer: View {
  @ObservedObject var workspace: Workspace
  @State private var confirming = false
  @FocusState private var focused: Bool
  @Environment(\.agentSkin) private var skin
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
      if confirming { confirmation }
      VStack(alignment: .leading, spacing: 8) {
        editor
        HStack(spacing: 6) {
          if workspace.selected == nil { options }
          access
          Spacer(minLength: 8)
          if running { stopButton } else { sendButton }
        }
      }
      .padding(.horizontal, 12)
      .padding(.top, 12)
      .padding(.bottom, 10)
      .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.inputCorner))
      .overlay(
        RoundedRectangle(cornerRadius: Theme.inputCorner).strokeBorder(
          focused ? skin.primary.opacity(0.6) : Palette.lineStrong, lineWidth: focused ? 1.5 : 1)
      )
      .shadow(color: .black.opacity(focused ? 0.08 : 0.04), radius: focused ? 14 : 8, y: 3)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
    .onChange(of: workspace.selected) { _, _ in confirming = false }
    .onChange(of: workspace.writeAccess) { _, allowed in if !allowed { confirming = false } }
  }

  private var editor: some View {
    ZStack(alignment: .topLeading) {
      // The hidden copy sizes the editor to its content between the frame limits.
      Text(workspace.draft.isEmpty ? " " : workspace.draft + " ")
        .font(Typo.body)
        .lineSpacing(2)
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(0)
        .accessibilityHidden(true)
      if workspace.draft.isEmpty {
        Text(placeholder)
          .font(Typo.body)
          .foregroundStyle(Palette.text3)
          .padding(.horizontal, 5)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
      TextEditor(text: $workspace.draft)
        .font(Typo.body)
        .lineSpacing(2)
        .scrollContentBackground(.hidden)
        .focused($focused)
        .accessibilityLabel("Message")
    }
    .frame(minHeight: 42, maxHeight: 220)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var placeholder: String {
    let name = workspace.selectedAgent?.agent.name ?? "Agent"
    return workspace.kind == .chat ? "给 \(name) 发消息，⌘↩ 发送" : "向 \(name) 提出研究问题，⌘↩ 发送"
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
        ControlLabel(
          text: workspace.writeAccess ? writeTitle : readTitle,
          symbol: workspace.writeAccess ? "pencil" : (isACP ? "lock.slash" : "lock"),
          tint: workspace.writeAccess ? Palette.warning : nil)
      }
      .menuStyle(.button)
      .buttonStyle(.plain)
      .menuIndicator(.hidden)
      .fixedSize()
      .help("权限模式")
      .accessibilityIdentifier("turn-write")
    } else {
      ControlLabel(text: "只读", symbol: "lock", chevron: false).fixedSize()
    }
  }

  private var sendButton: some View {
    Button {
      if workspace.writeAccess { confirming = true } else { workspace.send() }
    } label: {
      Image(systemName: "arrow.up")
        .font(.system(size: 12.5, weight: .bold))
        .foregroundStyle(canSend ? skin.ink : .white)
        .frame(width: 28, height: 28)
        .background(
          RoundedRectangle(cornerRadius: 8).fill(
            canSend ? AnyShapeStyle(skin.fill) : AnyShapeStyle(Palette.text3.opacity(0.5))))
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
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(Palette.canvas)
        .frame(width: 28, height: 28)
        .background(RoundedRectangle(cornerRadius: 8).fill(Palette.text))
    }
    .buttonStyle(.plain)
    .keyboardShortcut(".", modifiers: .command)
    .help("停止（⌘.）")
    .accessibilityLabel("停止")
    .accessibilityIdentifier("stop")
  }

  private var confirmation: some View {
    HStack(spacing: 10) {
      Image(systemName: "exclamationmark.shield.fill").foregroundStyle(Palette.warning)
      Text(
        isACP
          ? "此 ACP 程序将使用自身的本机工具权限处理这条消息。"
          : "\(workspace.selectedAgent?.agent.name ?? "Agent") 处理这条消息时可以修改项目文件\(workspace.selectedAgent?.toolApprovals == true ? "，每次操作会单独请求审批" : "")。"
      )
      .font(Typo.ui)
      .layoutPriority(1)
      Spacer(minLength: 8)
      Button("取消") { confirming = false }.buttonStyle(.loom(small: true))
      Button("确认发送") {
        confirming = false
        workspace.send()
        workspace.writeAccess = false
      }
      .buttonStyle(.loom(.primary, small: true))
      .accessibilityIdentifier("turn-confirm")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(Palette.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.warning.opacity(0.25), lineWidth: 1))
  }

  /// Project, agent and model for a conversation that has not started yet.
  @ViewBuilder private var options: some View {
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
      ControlLabel(
        text: workspace.projectName ?? (workspace.kind == .research ? "无项目" : "选择项目"),
        symbol: "folder")
    }
    .menuStyle(.button)
      .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityIdentifier("composer-project")
    if !workspace.composers.isEmpty {
      Menu {
        Picker("Agent", selection: $workspace.agent) {
          ForEach(workspace.composers) { settings in
            Label {
              Text(settings.agent.name)
            } icon: {
              Image(nsImage: settings.agent.menuIcon)
            }
            .tag(settings.agent)
          }
        }
        .pickerStyle(.inline)
        .labelsHidden()
      } label: {
        ControlLabel(
          text: workspace.selectedAgent?.agent.name ?? "Agent", symbol: "",
          tint: workspace.agent.tint, agent: workspace.agent)
      }
      .menuStyle(.button)
      .buttonStyle(.plain)
      .menuIndicator(.hidden)
      .fixedSize()
      .accessibilityIdentifier("composer-agent")
      .onChange(of: workspace.agent) { _, _ in workspace.model = "" }
      HStack(spacing: 5) {
        Image(systemName: "cpu").font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(Palette.text2)
        TextField(workspace.selectedAgent?.model ?? "默认模型", text: $workspace.model)
          .textFieldStyle(.plain)
          .font(Typo.caption)
          .frame(width: 96)
          .accessibilityLabel("模型")
      }
      .padding(.horizontal, 8)
      .frame(height: 24)
      .background(Palette.hover, in: RoundedRectangle(cornerRadius: 6))
    }
  }
}

/// Compact control label used by composer menus.
struct ControlLabel: View {
  let text: String
  let symbol: String
  var tint: Color? = nil
  var agent: Agent? = nil
  var chevron = true
  var body: some View {
    HStack(spacing: 5) {
      if let agent {
        AgentBadge(agent: agent, size: 14)
      } else {
        Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(tint ?? Palette.text2)
      }
      Text(text).lineLimit(1).truncationMode(.middle).frame(maxWidth: 180)
      if chevron {
        Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold))
          .foregroundStyle(Palette.text3)
      }
    }
    .font(Typo.caption.weight(.medium))
    .foregroundStyle(Palette.text)
    .padding(.horizontal, 8)
    .frame(height: 24)
    .background(
      (tint ?? Palette.text2).opacity(tint == nil ? 0.08 : 0.12), in: RoundedRectangle(cornerRadius: 6))
    .accessibilityElement(children: .combine)
  }
}
