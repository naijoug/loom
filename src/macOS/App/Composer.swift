import LoomCore
import SwiftUI

/// Message input. A new conversation also chooses project, agent and model here; every
/// chat picks who decides approvals: ask, automatic review or full access.
struct Composer: View {
  @ObservedObject var workspace: Workspace
  @FocusState private var focused: Bool
  @Environment(\.agentSkin) private var skin
  private var running: Bool { workspace.turns.last?.status == "running" }
  private var canSend: Bool {
    !(workspace.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      || (workspace.selected == nil && workspace.kind == .chat && workspace.project == nil)
      || workspace.selectedAgent?.available != true
      || workspace.selected.map(workspace.active.contains) == true)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let message = workspace.unsentMessage {
        HStack {
          Text("上次发送未成功").font(Typo.caption)
          Spacer()
          InsertDraftButton(workspace: workspace, text: message, recovering: true)
        }
      }
      VStack(alignment: .leading, spacing: 8) {
        editor
        HStack(spacing: 6) {
          if workspace.selected == nil {
            options
          } else if workspace.canPickChatModel {
            ModelChoice(workspace: workspace)
          } else if workspace.kind == .chat && workspace.activeAgent.isCustomACP {
            Text("此 ACP 会话不支持换模").font(Typo.caption).foregroundStyle(Palette.text3)
          }
          if workspace.pendingModel != nil {
            Button { workspace.cancelModelChange() } label: {
              Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .help("撤销换模")
            .accessibilityLabel("撤销换模")
            .accessibilityIdentifier("cancel-model-change")
            .disabled(workspace.modelBusy)
          }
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
        .onChange(of: workspace.focusRequest) { focused = true }
        .accessibilityLabel("Message")
    }
    .frame(minHeight: 42, maxHeight: 220)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var placeholder: String {
    let name = workspace.selectedAgent?.agent.name ?? "Agent"
    return workspace.kind == .chat ? "给 \(name) 发消息，⌘↩ 发送" : "向 \(name) 提出研究问题，⌘↩ 发送"
  }

  @ViewBuilder private var access: some View {
    if workspace.kind == .chat {
      AccessChoice(workspace: workspace)
    } else {
      ControlLabel(text: "只读", symbol: "lock", chevron: false).fixedSize()
    }
  }

  private var sendButton: some View {
    Button {
      workspace.send()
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

  /// Project, agent and model for a conversation that has not started yet.
  @ViewBuilder private var options: some View {
    ProjectChoice(workspace: workspace)
    if !workspace.composers.isEmpty {
      AgentChoice(workspace: workspace)
      ModelChoice(workspace: workspace)
    }
  }
}

/// Reuse a previous question without silently discarding an in-progress draft.
struct InsertDraftButton: View {
  @ObservedObject var workspace: Workspace
  let text: String
  var recovering = false
  @State private var choosing = false

  var body: some View {
    HStack(spacing: 6) {
      if choosing {
        Button("追加") { insert(append: true) }
        Button("替换草稿") { insert(append: false) }
        Button("取消") { choosing = false }
      } else {
        Button(recovering ? "取回原文" : "编辑后发送") {
          if workspace.draft.isEmpty { insert(append: false) } else { choosing = true }
        }
        .accessibilityIdentifier(recovering ? "recover-draft" : "turn-edit")
      }
    }
    .buttonStyle(.loom(small: true))
    .onChange(of: workspace.draftKey) { choosing = false }
  }

  private func insert(append: Bool) {
    workspace.insertDraft(text, append: append, recovering: recovering)
    choosing = false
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
