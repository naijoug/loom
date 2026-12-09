import LoomCore
import SwiftUI

/// Chat or Research page: header, transcript, pending approval and composer.
struct ConversationPage: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    VStack(spacing: 0) {
      header
      Divider().opacity(0.6)
      if workspace.turns.isEmpty {
        EmptyConversation(kind: workspace.kind)
      } else {
        Transcript(workspace: workspace)
      }
      VStack(spacing: 10) {
        if workspace.selectedAgent?.available != true { unavailableNotice }
        if let request = workspace.permission {
          ApprovalCard(workspace: workspace, request: request)
        }
        Composer(workspace: workspace)
      }
      .frame(maxWidth: Theme.readingWidth + 40)
      .padding(.horizontal, 24)
      .padding(.bottom, 18)
      .padding(.top, 6)
    }
    .inspector(
      isPresented: Binding(
        get: { workspace.source != nil }, set: { if !$0 { workspace.source = nil } })
    ) {
      SourceInspector(workspace: workspace)
        .inspectorColumnWidth(min: 300, ideal: 400, max: 640)
    }
  }

  private var header: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 5) {
        Text(workspace.item?.title.nilIfEmpty ?? workspace.kind.newTitle)
          .font(.title3.weight(.semibold))
          .lineLimit(1)
          .truncationMode(.tail)
          .textSelection(.enabled)
        if let item = workspace.item {
          HStack(spacing: 6) {
            MetaChip(text: item.agent.name, symbol: item.agent.symbol)
            MetaChip(text: workspace.projectName ?? "无项目", symbol: "folder")
            if let model = item.model { MetaChip(text: model, symbol: "cpu") }
            if item.kind == .research { MetaChip(text: "只读", symbol: "lock") }
          }
        } else {
          Text(
            workspace.kind == .chat
              ? "选择项目与 Agent，在下方输入第一条消息。" : "研究以只读方式运行，报告中的引用会链接到项目源码。"
          )
          .font(.callout)
          .foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 12)
  }

  private var unavailableNotice: some View {
    NoticeBanner(
      text: workspace.selected == nil
        ? (workspace.kind == .research
          ? "还没有支持只读 Research 的可用 Agent。" : "还没有可用的本机 Agent。")
        : "此会话的 Agent 已停用，或找不到可执行文件。",
      symbol: "info.circle.fill", tint: .blue
    ) {
      Button("打开 Agent 设置") { workspace.page = .settings }.controlSize(.small)
    }
  }
}

private struct EmptyConversation: View {
  let kind: Kind
  var body: some View {
    VStack(spacing: 14) {
      Image(systemName: kind == .chat ? "text.bubble.fill" : "doc.text.magnifyingglass")
        .font(.system(size: 30, weight: .medium))
        .foregroundStyle(Color.accentColor)
        .frame(width: 68, height: 68)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
      Text(kind == .chat ? "开始一段对话" : "提出一个研究问题")
        .font(.title2.weight(.semibold))
      Text(
        kind == .chat
          ? "Agent 会在所选项目中工作。默认只读；需要修改文件时，可逐回合授权。"
          : "Agent 只读取项目内容，回答中的源码引用可以点击查看并重新校验。"
      )
      .font(.callout)
      .foregroundStyle(.secondary)
      .multilineTextAlignment(.center)
      .frame(maxWidth: 380)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(24)
  }
}

private struct Transcript: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 30) {
          ForEach(workspace.turns) { turn in
            TurnView(workspace: workspace, turn: turn, isLast: turn.id == workspace.turns.last?.id)
              .id(turn.id)
          }
          Color.clear.frame(height: 1).id("bottom")
        }
        .frame(maxWidth: Theme.readingWidth)
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
      }
      .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
      .onChange(of: workspace.selected) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
      .onChange(of: workspace.turns.count) { _, _ in
        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
      }
      .onChange(of: workspace.turns.last?.answer) { _, _ in
        if workspace.turns.last?.status == "running" { proxy.scrollTo("bottom", anchor: .bottom) }
      }
    }
  }
}

/// One question and its answer, tools, references and status.
private struct TurnView: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let isLast: Bool
  @State private var showTools = false
  @State private var copied = false
  private var agent: Agent { workspace.item?.agent ?? workspace.agent }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Spacer(minLength: 72)
        Text(turn.question)
          .textSelection(.enabled)
          .lineSpacing(2)
          .padding(.horizontal, 14)
          .padding(.vertical, 9)
          .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
      }
      HStack(alignment: .top, spacing: 12) {
        AgentAvatar(agent: agent, size: 26)
        VStack(alignment: .leading, spacing: 10) {
          if !turn.tools.isEmpty { tools }
          if turn.answer.isEmpty && turn.status == "running" {
            HStack(spacing: 8) {
              ProgressView().controlSize(.small)
              Text("正在思考…").foregroundStyle(.secondary)
            }
          }
          if workspace.kind == .chat {
            if !turn.answer.isEmpty { AnswerText(text: turn.answer) }
          } else {
            ReferenceView(workspace: workspace, turn: turn)
          }
          footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }

  private var tools: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button {
        withAnimation(.snappy(duration: 0.2)) { showTools.toggle() }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "wrench.and.screwdriver")
          Text("工具活动 · \(turn.tools.count)")
          Image(systemName: "chevron.right")
            .font(.caption2.weight(.semibold))
            .rotationEffect(.degrees(showTools ? 90 : 0))
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Theme.fill, in: Capsule())
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("工具活动 \(turn.tools.count) 项")
      if showTools {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(Array(turn.tools.enumerated()), id: \.offset) { _, tool in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
              Image(systemName: "circle.fill").font(.system(size: 4)).foregroundStyle(.tertiary)
              Text(tool).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            }
          }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 8))
      }
    }
  }

  @ViewBuilder private var footer: some View {
    let showStatus = turn.status != "completed"
    let retry =
      workspace.kind == .research && isLast && turn.status != "running"
      && turn.status != "completed"
    if showStatus || !turn.detail.isEmpty || !turn.answer.isEmpty {
      HStack(spacing: 8) {
        if showStatus { TurnStatusBadge(status: turn.status) }
        if !turn.detail.isEmpty {
          Text(turn.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            .textSelection(.enabled)
        }
        if retry {
          Button {
            workspace.send(retry: turn)
          } label: {
            Label("重试", systemImage: "arrow.clockwise")
          }.controlSize(.small)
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
              .font(.caption)
              .foregroundStyle(.secondary)
              .frame(width: 22, height: 20)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .help("复制回答")
          .accessibilityLabel("复制回答")
        }
      }
    }
  }
}

/// Pending tool approval, shown inline above the composer of any page.
struct ApprovalCard: View {
  @ObservedObject var workspace: Workspace
  let request: PermissionRequest
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "hand.raised.fill")
          .foregroundStyle(.orange)
          .frame(width: 30, height: 30)
          .background(Color.orange.opacity(0.15), in: Circle())
        VStack(alignment: .leading, spacing: 3) {
          Text("允许这次操作？").font(.headline)
          HStack(spacing: 6) {
            MetaChip(text: request.agent.name, symbol: request.agent.symbol)
            MetaChip(text: request.tool, symbol: "wrench.and.screwdriver")
            Text(
              workspace.items.first(where: { $0.id == request.conversation })?.title
                ?? request.conversation
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
          }
        }
        Spacer(minLength: 0)
      }
      ScrollView([.vertical, .horizontal]) {
        Text(request.detail)
          .font(.system(.callout, design: .monospaced))
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .topLeading)
          .padding(10)
      }
      .frame(maxHeight: 150)
      .fixedSize(horizontal: false, vertical: true)
      .background(Theme.fill, in: RoundedRectangle(cornerRadius: 8))
      HStack {
        Button("停止回合", role: .destructive) { workspace.stop(request.runID) }
        Spacer()
        Button("拒绝") { workspace.answer(request, allow: false) }
          .accessibilityIdentifier("approval-deny")
        Button("仅允许这一次") { workspace.answer(request, allow: true) }
          .buttonStyle(.borderedProminent)
          .accessibilityIdentifier("approval-allow")
      }
    }
    .padding(14)
    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Color.orange.opacity(0.4), lineWidth: 1)
    )
    .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
    .transition(.move(edge: .bottom).combined(with: .opacity))
  }
}

/// Verified source lines, shown in the window's inspector column.
private struct SourceInspector: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Image(systemName: "doc.text").foregroundStyle(.secondary)
        Text(workspace.source?.title ?? "")
          .font(.system(.callout, design: .monospaced).weight(.medium))
          .lineLimit(1)
          .truncationMode(.middle)
          .textSelection(.enabled)
        Spacer(minLength: 4)
        if let text = workspace.source?.text {
          Button {
            copyToPasteboard(text)
          } label: {
            Image(systemName: "doc.on.doc")
          }.buttonStyle(.borderless).help("复制源码")
        }
        Button {
          workspace.source = nil
        } label: {
          Image(systemName: "xmark")
        }
        .buttonStyle(.borderless)
        .help("关闭")
        .accessibilityLabel("关闭源码")
        .accessibilityIdentifier("source-done")
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      Divider()
      if let source = workspace.source {
        if source.changed || source.failed {
          NoticeBanner(
            text: source.failed ? "无法读取这段引用。" : "此文件在报告生成后已修改，以下为当前内容。",
            tint: source.failed ? .red : .orange
          ).padding(12)
        }
        ScrollView([.vertical, .horizontal]) {
          Text(source.text)
            .font(.system(.callout, design: .monospaced))
            .lineSpacing(3)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(14)
        }
      }
    }
  }
}
