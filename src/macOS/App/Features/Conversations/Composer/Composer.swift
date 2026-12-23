import AppKit
import LoomCore
import SwiftUI

/// Which key sends a message; ⌘↩ always does. With Return sending, ⇧↩ starts a new line.
enum SendKey: String, CaseIterable {
  static let defaultsKey = "composer.sendKey"
  case enter = "return"
  case command
  var symbol: String { self == .enter ? "↩" : "⌘↩" }
  var title: String { self == .enter ? "↩ 发送，⇧↩ 换行" : "⌘↩ 发送，↩ 换行" }
}

/// Message input. A new conversation also chooses project, agent and model here; every
/// chat picks who decides approvals: ask, automatic review or full access.
struct Composer: View {
  @ObservedObject var workspace: Workspace
  @FocusState private var focused: Bool
  @Environment(\.agentSkin) private var skin
  @State private var dismissedAtDraft: String?
  /// The suggested file that Return picks.
  @State private var fileIndex = 0
  @AppStorage(SendKey.defaultsKey) private var sendKey = SendKey.enter.rawValue

  private var running: Bool { workspace.turns.last?.status == "running" }
  private var hasDraft: Bool {
    !workspace.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
  private var canSend: Bool {
    !( !hasDraft
      || (workspace.selected == nil && workspace.kind == .chat && workspace.project == nil)
      || workspace.project(workspace.currentProject)?.worktree?.removed == true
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
          highlighted: fileIndex,
          onSelect: { insert($0, for: query) },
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
        HStack(alignment: .bottom, spacing: 8) {
          // A narrow window moves the last controls to a second line.
          FlowLayout(spacing: 6) {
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
          }
          .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
          if running {
            if workspace.canSteer { steerButton }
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
    .onChange(of: activeFileQuery?.query) { fileIndex = 0 }
    .onChange(of: workspace.draft) { _, newValue in
      if dismissedAtDraft != nil && dismissedAtDraft != newValue {
        dismissedAtDraft = nil
      }
    }
    .onChange(of: workspace.projectPath) { workspace.refreshProjectFiles() }
  }

  private func insert(_ file: ProjectFileCandidate, for query: FileReferenceQuery) {
    workspace.draft = ProjectFileIndex.insert(
      file.relativePath, into: workspace.draft, replacing: query)
    dismissedAtDraft = nil
    focused = true
  }

  /// Return sends (or picks the highlighted file), arrows move through the file suggestions.
  /// Everything else, and every key while an input method is composing, stays with the editor.
  private func handle(_ press: KeyPress) -> KeyPress.Result {
    if (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() == true { return .ignored }
    guard press.modifiers.isDisjoint(with: [.command, .shift, .option, .control]) else { return .ignored }
    if let query = activeFileQuery {
      let files = fileCandidates
      switch press.key {
      case .downArrow where !files.isEmpty: fileIndex = min(fileIndex + 1, files.count - 1)
      case .upArrow where !files.isEmpty: fileIndex = max(fileIndex - 1, 0)
      case .return where !files.isEmpty, .tab where !files.isEmpty:
        insert(files[min(fileIndex, files.count - 1)], for: query)
      case .escape: dismissedAtDraft = workspace.draft
      default: return press.key == .return ? submit() : .ignored
      }
      return .handled
    }
    return press.key == .return ? submit() : .ignored
  }

  private func submit() -> KeyPress.Result {
    guard sendKey == SendKey.enter.rawValue else { return .ignored }
    if running {
      guard canEnqueue else { return hasDraft ? .ignored : .handled }
      workspace.enqueue()
    } else if canSend {
      workspace.send()
    }
    return .handled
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
        .onKeyPress(keys: [.return, .tab, .escape, .upArrow, .downArrow], action: handle)
        .accessibilityLabel("Message")
    }
    .frame(minHeight: 42, maxHeight: 220)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var placeholder: String {
    let name = workspace.selectedAgent?.agent.name ?? "Agent"
    let key = SendKey(rawValue: sendKey)?.symbol ?? "↩"
    if running && workspace.chatQueueSupported && workspace.selected != nil {
      return workspace.canSteer
        ? "运行中：⇧⌘↩ 引导这一轮，\(key) 排到下一轮"
        : "运行中：输入下一条消息，\(key) 加入队列"
    }
    if workspace.kind == .research, workspace.selected != nil, workspace.brief.planFirst {
      return "说说计划要怎样调整，\(key) 重新列计划"
    }
    return workspace.kind == .chat
      ? "给 \(name) 发消息，\(key) 发送，@ 引用项目文件"
      : "向 \(name) 提出研究问题，\(key) 发送"
  }

  @ViewBuilder private var access: some View {
    if workspace.kind == .chat {
      AccessChoice(workspace: workspace)
    } else {
      BriefChoice(workspace: workspace)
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

  /// Loom Agent only: the message joins the running turn after its current tool step.
  private var steerButton: some View {
    Button {
      workspace.steer()
    } label: {
      HStack(spacing: 4) {
        Image(systemName: "arrow.turn.down.right")
          .font(.system(size: 11, weight: .semibold))
        Text("引导")
          .font(Typo.caption.weight(.semibold))
      }
      .foregroundStyle(hasDraft ? skin.ink : .white)
      .padding(.horizontal, 9)
      .frame(height: 28)
      .background(
        RoundedRectangle(cornerRadius: 8).fill(
          hasDraft ? AnyShapeStyle(skin.fill) : AnyShapeStyle(Palette.text3.opacity(0.45))))
    }
    .buttonStyle(.plain)
    .keyboardShortcut(.return, modifiers: [.command, .shift])
    .disabled(!hasDraft)
    .help("发给正在运行的这一轮，在当前工具步骤后生效（⇧⌘↩）")
    .accessibilityLabel("引导")
    .accessibilityIdentifier("steer")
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
    CheckoutChoice(workspace: workspace)
    if !workspace.composers.isEmpty {
      AgentChoice(workspace: workspace)
      ModelChoice(workspace: workspace)
    }
  }
}
