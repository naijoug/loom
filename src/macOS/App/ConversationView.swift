import LoomCore
import SwiftUI

/// Chat: one reading column of questions and answers with the composer below.
struct ChatPage: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    VStack(spacing: 0) {
      ConversationHeader(workspace: workspace)
      if workspace.turns.isEmpty {
        EmptyState(workspace: workspace)
      } else {
        ScrollToBottom(workspace: workspace) {
          LazyVStack(alignment: .leading, spacing: 28) {
            if workspace.olderBoundary != nil {
              Button(workspace.loadingOlder ? "正在加载…" : "加载更早的消息") { workspace.loadOlder() }
                .buttonStyle(.loom(small: true))
                .disabled(workspace.loadingOlder)
                .accessibilityIdentifier("load-earlier")
                .frame(maxWidth: .infinity)
            }
            ForEach(workspace.timelines, id: \.turn.id) { snapshot in
              ChatTurn(workspace: workspace, snapshot: snapshot)
                .id(snapshot.turn.id)
                .trackTranscriptTurn(snapshot.turn.id)
            }
            if workspace.recoveringTimeline {
              Label("正在重新连接…", systemImage: "arrow.triangle.2.circlepath")
                .font(Typo.caption).foregroundStyle(Palette.text2)
            }
          }
          .frame(maxWidth: Theme.readingWidth)
          .padding(.horizontal, 32)
          .padding(.vertical, 28)
          .frame(maxWidth: .infinity)
        }
      }
      ComposerDock(workspace: workspace, width: Theme.readingWidth)
    }
    .environment(\.agentSkin, workspace.activeAgent.skin)
    .animation(.easeOut(duration: 0.2), value: workspace.activeAgent)
  }
}

/// Title and metadata of the open conversation.
struct ConversationHeader: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    PageHeader(workspace: workspace, title: workspace.item?.title.nilIfEmpty ?? workspace.kind.newTitle) {
      if let item = workspace.item {
        HStack(spacing: 6) {
          AgentChip(agent: item.agent)
          MetaChip(text: workspace.projectName ?? "无项目", symbol: "folder")
          if let model = item.model { MetaChip(text: model, symbol: "cpu") }
          if item.kind == .research { MetaChip(text: "只读", symbol: "lock") }
          UsageSummary(turns: workspace.turns, earlier: workspace.earlierMetrics)
        }
      } else {
        Text(
          workspace.kind == .chat
            ? "选择项目与 Agent，在下方输入第一条消息" : "研究只读运行，报告中的引用可与源码对照阅读"
        )
        .font(Typo.caption)
        .foregroundStyle(Palette.text2)
      }
    } actions: {
      EmptyView()
    }
  }
}

/// Composer area pinned to the bottom of a page, with notices and approvals above it.
struct ComposerDock: View {
  @ObservedObject var workspace: Workspace
  let width: CGFloat
  var body: some View {
    VStack(spacing: 10) {
      if workspace.selectedAgent?.available != true {
        NoticeBanner(
          text: workspace.selected == nil
            ? (workspace.kind == .research
              ? "还没有支持只读 Research 的可用 Agent。" : "还没有可用的本机 Agent。")
            : "此会话的 Agent 已停用，或找不到可执行文件。",
          symbol: "info.circle.fill", tint: Palette.accent
        ) {
          Button("打开设置") { workspace.page = .settings }.buttonStyle(.loom(small: true))
        }
      }
      if let request = workspace.currentApprovals.first {
        ApprovalCard(workspace: workspace, request: request).id(request.id)
      } else if let other = workspace.pending.first {
        ApprovalLink(workspace: workspace, request: other)
      }
      Composer(workspace: workspace)
    }
    .frame(maxWidth: width + 16)
    .padding(.horizontal, 24)
    .padding(.top, 8)
    .padding(.bottom, 20)
    .frame(maxWidth: .infinity)
  }
}

/// Start of a new conversation: the chosen agent's icon and the agents to pick from.
struct EmptyState: View {
  @ObservedObject var workspace: Workspace
  private var kind: Kind { workspace.kind }
  var body: some View {
    VStack(spacing: 18) {
      if workspace.selectedAgent != nil {
        AgentAvatar(agent: workspace.agent, size: 64)
          .id(workspace.agent)
          .transition(.scale(scale: 0.85).combined(with: .opacity))
      } else {
        Image(systemName: kind == .chat ? "bubble.left.and.text.bubble.right" : "doc.text.magnifyingglass")
          .font(.system(size: 26, weight: .medium))
          .foregroundStyle(Palette.accent)
          .frame(width: 64, height: 64)
          .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 18))
      }
      VStack(spacing: 6) {
        Text(kind == .chat ? "开始一段对话" : "提出一个研究问题").font(Typo.title)
        Text(
          kind == .chat
            ? "Agent 在所选项目中工作。遇到编辑文件、运行命令等操作时，\n按输入框左下角的权限决定：问我、自动审核或全部授权。"
            : "Agent 只读取项目内容，生成一份可对照源码阅读的报告。\n报告中的每处引用都会重新校验文件与行号。"
        )
        .font(Typo.ui)
        .foregroundStyle(Palette.text2)
        .multilineTextAlignment(.center)
        .lineSpacing(3)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(24)
  }
}

/// A question bubble followed by the agent's answer.
private struct ChatTurn: View {
  @ObservedObject var workspace: Workspace
  let snapshot: TurnSnapshot
  private var turn: Turn { snapshot.turn }
  @State private var showTools = false
  @Environment(\.agentSkin) private var skin
  private var agent: Agent { workspace.item?.agent ?? workspace.agent }
  var body: some View {
    let tools = ToolActivitySummary(snapshot)
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Spacer(minLength: 96)
        Text(turn.question)
          .font(Typo.body)
          .lineSpacing(3)
          .textSelection(.enabled)
          .padding(.horizontal, 14)
          .padding(.vertical, 9)
          .background(skin.bubble, in: RoundedRectangle(cornerRadius: 14))
      }
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          AgentAvatar(agent: agent, size: 22)
          Text(agent.name).font(Typo.uiMedium).foregroundStyle(agent.tint)
          if !tools.entries.isEmpty { ToolActivity(tools: tools, open: $showTools) }
          Spacer(minLength: 0)
        }
        if let attempt = turn.attempt {
          let requested = attempt.requestedModel ?? "Agent 默认"
          let report = attempt.reportedModel.flatMap { $0 == requested ? nil : $0 }
          HStack(spacing: 6) {
            Text(report.map { "请求 \(requested) · 报告 \($0)" } ?? "请求 \(requested)")
              .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
              .accessibilityIdentifier("turn-model")
            if attempt.modelChanged {
              Text("已切换模型 · 已重建上下文")
                .help("新模型只接收最近的成功问答，不沿用原会话句柄。")
                .accessibilityIdentifier("model-rebuilt")
            }
          }
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
        }
        if snapshot.legacy && showTools { ToolList(tools: tools.entries) }
        ForEach(snapshot.blocks) { block in
          if let text = block.text, !text.isEmpty {
            AnswerText(text: text)
          } else if let tool = block.marker?.tool {
            ToolCard(tool: tool, expandAll: showTools)
          } else if let notice = block.marker?.notice {
            Text(notice).font(Typo.caption).foregroundStyle(Palette.text2)
              .textSelection(.enabled).padding(.leading, 8)
              .overlay(alignment: .leading) { Rectangle().fill(Palette.lineStrong).frame(width: 2) }
          }
        }
        if turn.answer.isEmpty && turn.status == "running" {
          Thinking(agent: agent, activity: snapshot.tools.last(where: { $0.state == .running })?.name,
            since: turn.metrics?.started)
        }
        TurnFooter(workspace: workspace, turn: turn, isLast: turn.id == workspace.turns.last?.id)
      }
    }
  }
}

/// Live mark before the first words arrive: agent-coloured dots, a shimmering label,
/// the latest tool call and the time spent so far.
struct Thinking: View {
  let agent: Agent
  var activity: String? = nil
  /// When the daemon started the turn, so the timer survives reopening the conversation.
  var since: Double? = nil
  @State private var appeared = Date()
  private var started: Date { since.map { Date(timeIntervalSince1970: $0) } ?? appeared }

  var body: some View {
    HStack(spacing: 10) {
      RunningDots(tint: agent.tint, size: 5.5)
      ShimmerText(
        text: activity.map { "正在执行 · " + $0 } ?? "正在思考", base: Palette.text3,
        highlight: agent.tint
      )
      .lineLimit(1)
      .truncationMode(.middle)
      TimelineView(.periodic(from: started, by: 1)) { context in
        Text(elapsed(context.date))
          .font(Typo.monoSmall)
          .foregroundStyle(Palette.text3)
          .monospacedDigit()
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 30)
    .background(agent.tint.opacity(0.07), in: Capsule())
    .overlay(Capsule().strokeBorder(agent.tint.opacity(0.16), lineWidth: 1))
    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(activity.map { "正在执行 " + $0 } ?? "正在思考")
  }

  private func elapsed(_ now: Date) -> String {
    let s = max(0, Int(now.timeIntervalSince(started)))
    return s < 60 ? "\(s)s" : "\(s / 60)m \(s % 60)s"
  }
}

/// Summary stays in the transcript. Disclosure is user-owned across live updates.
struct ToolCard: View {
  let tool: ToolEvent
  let expandAll: Bool
  @State private var override: Bool?
  private var expanded: Bool { override ?? expandAll }
  private var status: (String, String, Color) {
    switch tool.state {
    case .running: ("执行中", "clock", Palette.warning)
    case .succeeded: ("已完成", "checkmark.circle", Palette.success)
    case .failed: ("执行失败", "exclamationmark.circle", Palette.danger)
    case .unknown: ("结果未知", "questionmark.circle", Palette.text2)
    case .missing: ("未返回结果", "minus.circle", Palette.text2)
    }
  }
  private var name: String {
    switch tool.name {
    case "commandExecution", "Bash", "execute": "命令"
    case "fileChange", "Edit", "edit": "编辑文件"
    case "Read", "read": "读取文件"
    case "Write": "写入文件"
    case "tool", "tool result": "工具活动"
    default: tool.name
    }
  }
  private var details: String {
    var lines = [tool.target ?? tool.name]
    if let changes = tool.changes { lines.append("工具报告 · " + changes) }
    if let code = tool.exitCode { lines.append("退出码 \(code)") }
    if let output = tool.output { lines.append(output) }
    if tool.truncated { lines.append("预览已截断") }
    return lines.joined(separator: "\n")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button { override = !expanded } label: {
        HStack(spacing: 8) {
          Image(systemName: status.1).foregroundStyle(status.2)
          Text(name).font(Typo.uiMedium).lineLimit(1)
          if let target = tool.target {
            Text(target).font(Typo.monoSmall).foregroundStyle(Palette.text2)
              .lineLimit(1).truncationMode(.middle)
          }
          Spacer(minLength: 4)
          if tool.state == .failed, let code = tool.exitCode {
            Text("退出码 \(code)").foregroundStyle(Palette.danger)
          }
          if let duration = tool.duration {
            Text(TurnMetrics.duration(duration)).monospacedDigit().foregroundStyle(Palette.text3)
          }
          Text(status.0).foregroundStyle(status.2)
          Image(systemName: expanded ? "chevron.up" : "chevron.down").foregroundStyle(Palette.text3)
        }
        .font(Typo.caption)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("tool-card-\(tool.id)")
      .accessibilityValue(expanded ? "已展开" : "已收起")
      if expanded {
        Divider()
        HStack(alignment: .top) {
          Text(details).font(Typo.monoSmall).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
          Button { copyToPasteboard(details) } label: { Image(systemName: "doc.on.doc") }
            .buttonStyle(IconButtonStyle(size: 22)).help("复制工具摘要").accessibilityLabel("复制工具摘要")
        }
      }
    }
    .padding(.horizontal, 12).padding(.vertical, 9)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line))
    .onChange(of: expandAll) { override = nil }
  }
}

/// Toggle for the tools the agent used in a turn; the list expands inline below.
struct ToolActivity: View {
  let tools: ToolActivitySummary
  private var title: String { tools.count.map { "\($0) 次工具调用" } ?? "工具活动" }
  @Binding var open: Bool
  var body: some View {
    Button {
      withAnimation(.snappy(duration: 0.2)) { open.toggle() }
    } label: {
      HStack(spacing: 5) {
        Image(systemName: "wrench.and.screwdriver").font(.system(size: 10, weight: .semibold))
        Text(title)
        Image(systemName: "chevron.down")
          .font(.system(size: 8, weight: .bold))
          .rotationEffect(.degrees(open ? 180 : 0))
      }
      .font(Typo.caption)
      .foregroundStyle(open ? Palette.text : Palette.text2)
      .padding(.horizontal, 8)
      .frame(height: 20)
      .background(Palette.hover, in: RoundedRectangle(cornerRadius: 5))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
  }
}

struct ToolList: View {
  let tools: [String]
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      ForEach(Array(tools.enumerated()), id: \.offset) { index, tool in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text("\(index + 1)").font(Typo.monoSmall).foregroundStyle(Palette.text3)
            .frame(width: 16, alignment: .trailing)
          Text(tool).font(Typo.monoSmall).foregroundStyle(Palette.text2).textSelection(.enabled)
        }
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
  }
}

/// Status, detail, retry and copy for a turn.
struct TurnFooter: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let isLast: Bool
  @State private var copied = false
  var body: some View {
    let failure = turn.status == "failed" ? turn.errorKind : nil
    let showStatus = turn.status != "completed" && failure == nil
    let ended = isLast && turn.status != "running" && turn.status != "completed"
    let chat = workspace.kind == .chat
    let retry = ended && (chat ? workspace.chatRetrySupported : failure == nil)
    if let failure {
      FailureCard(workspace: workspace, turn: turn, kind: failure, canRetry: ended && !chat)
    }
    HStack(spacing: 8) {
      if showStatus { TurnStatusBadge(status: turn.status) }
      if failure == nil, !turn.detail.isEmpty {
        Text(turn.detail).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(2)
          .textSelection(.enabled)
      }
      if retry && !chat {
        Button {
          workspace.send(retry: turn)
        } label: {
          Label("重试", systemImage: "arrow.clockwise")
        }.buttonStyle(.loom(small: true))
      }
      if turn.status != "running", let line = turn.metrics?.summary, !line.isEmpty {
        Text(line)
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .monospacedDigit()
          .lineLimit(1)
          .help(turn.metrics?.usage.context.map { "上下文 " + TurnUsage.count($0) } ?? "")
          .accessibilityIdentifier("turn-usage")
      }
      Spacer(minLength: 0)
      if !turn.answer.isEmpty {
        Button {
          copyToPasteboard(turn.answer)
          copied = true
          Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
          }
        } label: {
          Image(systemName: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(IconButtonStyle(size: 22))
        .help("复制")
        .accessibilityLabel("复制回答")
      }
    }
    if chat && ended {
      VStack(alignment: .leading, spacing: 6) {
        if retry {
          Text("上次可能已修改文件。重试权限 · \(workspace.access(for: workspace.activeAgent).title)")
            .font(Typo.caption).foregroundStyle(Palette.text2)
        }
        HStack {
          if retry {
            Button { workspace.send(retry: turn) } label: {
              Label(workspace.pendingModel == nil ? "重试" : "换模型重试", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.loom(small: true))
            .accessibilityIdentifier("turn-retry")
            .disabled(workspace.selectedAgent?.available != true)
          }
          InsertDraftButton(workspace: workspace, text: turn.question)
        }
        .disabled(workspace.selected.map(workspace.active.contains) == true)
      }
    }
  }
}

/// A request from another chat is actionable only after navigating to its source.
struct ApprovalLink: View {
  @ObservedObject var workspace: Workspace
  let request: PermissionRequest
  var body: some View {
    Button {
      workspace.open(request.conversation, kind: .chat)
    } label: {
      let title = workspace.statuses[request.conversation]?.title.nilIfEmpty ?? request.agent.name
      Label("前往审批 · \(title)", systemImage: "hand.raised").lineLimit(1)
    }
    .buttonStyle(.loom(small: true))
    .accessibilityIdentifier("approval-open")
  }
}

/// Pending tool approval in the chat that owns it.
struct ApprovalCard: View {
  @ObservedObject var workspace: Workspace
  let request: PermissionRequest
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        Image(systemName: "hand.raised.fill")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Palette.warning)
          .frame(width: 28, height: 28)
          .background(Palette.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
        VStack(alignment: .leading, spacing: 4) {
          Text("\(request.agent.name) 请求执行 \(request.tool)").font(Typo.uiMedium)
          if workspace.currentApprovals.count > 1 {
            Text("另有 \(workspace.currentApprovals.count - 1) 项等待审批").font(Typo.caption)
          }
          Text(
            workspace.items.first(where: { $0.id == request.conversation })?.title
              ?? request.conversation
          )
          .font(Typo.caption)
          .foregroundStyle(Palette.text2)
          .lineLimit(1)
        }
        Spacer(minLength: 0)
      }
      ScrollView([.vertical, .horizontal]) {
        Text(request.detail)
          .font(Typo.mono)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .topLeading)
          .padding(10)
      }
      .frame(maxHeight: 140)
      .fixedSize(horizontal: false, vertical: true)
      .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
      HStack(spacing: 8) {
        Button("停止回合") { workspace.stop(request.runID) }.buttonStyle(.loom(.danger))
        Spacer()
        Button("拒绝") { workspace.answer(request, allow: false) }
          .buttonStyle(.loom())
          .accessibilityIdentifier("approval-deny")
        Button("仅允许这一次") { workspace.answer(request, allow: true) }
          .buttonStyle(.loom(.primary))
          .accessibilityIdentifier("approval-allow")
      }
    }
    .padding(14)
    .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.warning.opacity(0.45), lineWidth: 1))
    .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
  }
}
