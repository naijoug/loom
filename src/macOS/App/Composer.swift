import LoomCore
import SwiftUI

/// Message input. A new conversation also chooses project, agent and model here; every
/// chat picks who decides approvals: ask, automatic review or full access.
struct Composer: View {
  @ObservedObject var workspace: Workspace
  @FocusState private var focused: Bool
  @Environment(\.agentSkin) private var skin
  @State private var dismissedAtDraft: String?

  private var running: Bool { workspace.turns.last?.status == "running" }
  private var hasDraft: Bool {
    !workspace.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
  private var canSend: Bool {
    !( !hasDraft
      || (workspace.selected == nil && workspace.kind == .chat && workspace.project == nil)
      || workspace.selectedAgent?.available != true
      || workspace.selected.map(workspace.active.contains) == true)
  }
  private var canEnqueue: Bool {
    workspace.chatQueueSupported && workspace.selected != nil && hasDraft
      && workspace.selectedAgent?.available == true
  }
  private var activeFileQuery: FileReferenceQuery? {
    guard workspace.projectPath != nil, dismissedAtDraft != workspace.draft else { return nil }
    return FileReferenceQuery.detect(in: workspace.draft)
  }
  private var fileCandidates: [ProjectFileCandidate] {
    guard let query = activeFileQuery else { return [] }
    return workspace.fileCandidates(for: query.query, limit: 8)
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
      if workspace.chatQueueSupported && !workspace.queuedTurns.isEmpty {
        QueuedTurnsStrip(workspace: workspace, running: running)
      }
      if let query = activeFileQuery {
        FileReferencePopup(
          query: query,
          candidates: fileCandidates,
          truncated: workspace.projectFiles?.truncated == true,
          onSelect: { candidate in
            workspace.draft = ProjectFileIndex.insert(
              candidate.relativePath, into: workspace.draft, replacing: query)
            dismissedAtDraft = nil
            focused = true
          },
          onDismiss: { dismissedAtDraft = workspace.draft }
        )
        .task(id: workspace.projectPath) { workspace.refreshProjectFiles() }
      }
      VStack(alignment: .leading, spacing: 8) {
        editor
        if running && workspace.chatQueueSupported && workspace.kind == .chat
          && workspace.access(for: workspace.activeAgent) == .full
        {
          Label("排队消息不保留「全部授权」，将以「问我」执行", systemImage: "shield.lefthalf.filled")
            .font(Typo.caption)
            .foregroundStyle(Palette.warning)
        }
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
          if workspace.projectPath != nil {
            Button {
              insertAtTrigger()
            } label: {
              ControlLabel(text: "文件", symbol: "at", chevron: false).fixedSize()
            }
            .buttonStyle(.plain)
            .help("引用项目文件（输入 @ 搜索）")
            .accessibilityLabel("引用项目文件")
            .accessibilityIdentifier("composer-at-file")
          }
          Spacer(minLength: 8)
          if running {
            if workspace.chatQueueSupported && workspace.selected != nil {
              enqueueButton
            }
            stopButton
          } else {
            sendButton
          }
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
    .onChange(of: workspace.draft) { _, newValue in
      if dismissedAtDraft != nil && dismissedAtDraft != newValue {
        dismissedAtDraft = nil
      }
    }
    .onChange(of: workspace.projectPath) { workspace.refreshProjectFiles() }
  }

  private func insertAtTrigger() {
    workspace.refreshProjectFiles()
    dismissedAtDraft = nil
    if workspace.draft.isEmpty || workspace.draft.last?.isWhitespace == true {
      workspace.draft += "@"
    } else {
      workspace.draft += " @"
    }
    focused = true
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
    if running && workspace.chatQueueSupported && workspace.selected != nil {
      return "运行中：输入下一条消息加入队列，⌘↩ 排队，输入 @ 引用项目文件"
    }
    return workspace.kind == .chat
      ? "给 \(name) 发消息，⌘↩ 发送，输入 @ 引用项目文件"
      : "向 \(name) 提出研究问题，⌘↩ 发送"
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

  private var enqueueButton: some View {
    Button {
      workspace.enqueue()
    } label: {
      HStack(spacing: 4) {
        Image(systemName: "text.badge.plus")
          .font(.system(size: 11, weight: .semibold))
        Text("排队")
          .font(Typo.caption.weight(.semibold))
      }
      .foregroundStyle(canEnqueue ? skin.ink : .white)
      .padding(.horizontal, 9)
      .frame(height: 28)
      .background(
        RoundedRectangle(cornerRadius: 8).fill(
          canEnqueue ? AnyShapeStyle(skin.fill) : AnyShapeStyle(Palette.text3.opacity(0.45))))
    }
    .buttonStyle(.plain)
    .keyboardShortcut(.return, modifiers: .command)
    .disabled(!canEnqueue)
    .help("加入下一轮待发队列（⌘↩）")
    .accessibilityLabel("排队")
    .accessibilityIdentifier("enqueue")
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

/// Daemon-hosted next-turn queue strip rendered above the composer.
private struct QueuedTurnsStrip: View {
  @ObservedObject var workspace: Workspace
  let running: Bool
  @State private var editingID: String?
  @State private var editText = ""

  private var hasPaused: Bool {
    workspace.queuedTurns.contains { $0.state == .paused }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Label("待发队列 · \(workspace.queuedTurns.count)", systemImage: "list.bullet.indent")
          .font(Typo.caption.weight(.semibold))
          .foregroundStyle(Palette.text2)
        if hasPaused {
          Text("已暂停")
            .font(Typo.caption.weight(.medium))
            .foregroundStyle(Palette.warning)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(Palette.warning.opacity(0.12), in: Capsule())
        }
        Spacer(minLength: 8)
        if hasPaused && !running {
          Button("继续队列") { workspace.resumeQueue() }
            .buttonStyle(.loom(.primary, small: true))
            .accessibilityIdentifier("queue-resume")
        }
      }
      ForEach(Array(workspace.queuedTurns.enumerated()), id: \.element.id) { index, item in
        row(index: index, item: item)
      }
    }
    .padding(10)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.line, lineWidth: 1))
    .accessibilityIdentifier("queued-turns-strip")
  }

  @ViewBuilder private func row(index: Int, item: QueuedTurn) -> some View {
    let busy = item.state == .dispatching
    VStack(alignment: .leading, spacing: 6) {
      if editingID == item.id {
        HStack(spacing: 6) {
          TextField("编辑待发消息", text: $editText)
            .textFieldStyle(.loom)
            .onSubmit { saveEdit(item) }
            .accessibilityIdentifier("queue-edit-field")
          Button("保存") { saveEdit(item) }
            .buttonStyle(.loom(.primary, small: true))
            .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("queue-edit-save")
          Button("取消") { editingID = nil }
            .buttonStyle(.loom(.ghost, small: true))
        }
      } else {
        HStack(alignment: .top, spacing: 8) {
          Text("\(index + 1).")
            .font(Typo.monoSmall.weight(.semibold))
            .foregroundStyle(Palette.text3)
            .frame(width: 18, alignment: .trailing)
          VStack(alignment: .leading, spacing: 3) {
            Text(item.question)
              .font(Typo.ui)
              .foregroundStyle(Palette.text)
              .lineLimit(3)
              .textSelection(.enabled)
            HStack(spacing: 6) {
              if item.access != .read {
                MetaChip(text: item.access.title, symbol: item.access.symbol)
              }
              if item.modelSpecified {
                MetaChip(text: item.nextModel ?? "默认模型", symbol: "cpu")
              }
              if busy {
                Text("正在发送…").font(Typo.caption).foregroundStyle(Palette.accent)
              } else if let notice = item.notice, !notice.isEmpty {
                Text(notice).font(Typo.caption).foregroundStyle(Palette.warning).lineLimit(2)
              }
            }
          }
          Spacer(minLength: 4)
          HStack(spacing: 4) {
            Button {
              editingID = item.id
              editText = item.question
            } label: {
              Image(systemName: "pencil")
            }
            .buttonStyle(IconButtonStyle(size: 22))
            .help("编辑")
            .accessibilityLabel("编辑排队消息")
            .accessibilityIdentifier("queue-edit-\(item.id)")
            .disabled(busy)

            Button {
              workspace.cancelQueuedTurn(item, recallToDraft: true)
            } label: {
              Image(systemName: "arrow.uturn.down")
            }
            .buttonStyle(IconButtonStyle(size: 22))
            .help("取回草稿")
            .accessibilityLabel("取回排队消息到输入框")
            .accessibilityIdentifier("queue-recall-\(item.id)")
            .disabled(busy)

            Button {
              workspace.cancelQueuedTurn(item, recallToDraft: false)
            } label: {
              Image(systemName: "xmark")
            }
            .buttonStyle(IconButtonStyle(size: 22))
            .help("移除")
            .accessibilityLabel("移除排队消息")
            .accessibilityIdentifier("queue-cancel-\(item.id)")
            .disabled(busy)
          }
        }
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.line, lineWidth: 1))
  }

  private func saveEdit(_ item: QueuedTurn) {
    let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    workspace.updateQueuedTurn(item, question: trimmed)
    editingID = nil
  }
}

/// Bounded workspace-scoped `@` file reference suggestion popup above the composer.
private struct FileReferencePopup: View {
  let query: FileReferenceQuery
  let candidates: [ProjectFileCandidate]
  let truncated: Bool
  let onSelect: (ProjectFileCandidate) -> Void
  let onDismiss: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        Image(systemName: "doc.text.magnifyingglass")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(Palette.text3)
        Text(query.query.isEmpty ? "引用项目文件" : "匹配 @\(query.query)")
          .font(Typo.caption.weight(.semibold))
          .foregroundStyle(Palette.text2)
        if truncated {
          Text("仅索引前 \(ProjectFileIndex.defaultMaxIndexedFiles) 项")
            .font(Typo.caption)
            .foregroundStyle(Palette.text3)
        }
        Spacer(minLength: 8)
        Button(action: onDismiss) {
          Image(systemName: "xmark")
        }
        .buttonStyle(IconButtonStyle(size: 20))
        .help("关闭文件建议")
        .accessibilityLabel("关闭文件建议")
      }
      .padding(.horizontal, 8)
      .padding(.top, 4)

      if candidates.isEmpty {
        Text("没有匹配的项目文件")
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
      } else {
        VStack(spacing: 2) {
          ForEach(candidates) { candidate in
            Button {
              onSelect(candidate)
            } label: {
              HStack(spacing: 8) {
                Image(systemName: "doc.text")
                  .font(.system(size: 11))
                  .foregroundStyle(Palette.text3)
                  .frame(width: 16)
                Text(candidate.fileName)
                  .font(Typo.monoSmall.weight(.medium))
                  .foregroundStyle(Palette.text)
                  .lineLimit(1)
                if !candidate.directory.isEmpty {
                  Text(candidate.directory)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.text3)
                    .lineLimit(1)
                    .truncationMode(.head)
                }
                Spacer(minLength: 6)
              }
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityIdentifier("file-ref-\(candidate.relativePath)")
          }
        }
      }
    }
    .padding(6)
    .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.lineStrong, lineWidth: 1)
    )
    .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
    .accessibilityIdentifier("file-reference-popup")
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
