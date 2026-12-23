import LoomCore
import SwiftUI

/// What a Chat or Research page shows before the first question: what is missing before the user
/// can start, questions to begin with, and recent conversations to continue.
struct EmptyState: View {
  @ObservedObject var workspace: Workspace
  private var kind: Kind { workspace.kind }
  /// The bot whose conversation is still empty; it has its own greeting and no chat history.
  private var bot: Bot? { workspace.bot(for: workspace.selected) }

  private var heading: String {
    if let bot { return "和 \(bot.name) 说点什么" }
    return kind == .chat ? "开始一段对话" : "提出一个研究问题"
  }
  private var explanation: String {
    if bot != nil { return "它记得你交代过的事。要按时间执行，请在右上角添加定时任务。" }
    return kind == .chat
      ? "Agent 在所选项目里工作，改文件或运行命令前按你选的权限处理。"
      : "选一种开始，或直接在下方写问题。研究只读取资料，不会修改项目。"
  }

  private var recent: [Conversation] {
    let user = Set(workspace.userProjects.map(\.id)), bots = workspace.botConversationIDs
    return Array(
      workspace.items.filter {
        $0.archived != true && !bots.contains($0.id) && ($0.project.map(user.contains) ?? true)
      }
      .sorted { ($0.updated ?? 0) > ($1.updated ?? 0) }
      .prefix(3))
  }

  /// Short names for the chips, and the full question each one puts in the composer.
  private var examples: [(title: String, symbol: String, prompt: String)] {
    if bot != nil {
      return [
        ("能做什么", "sparkles", "你能帮我做哪些事？用几句话说明。"),
        ("记住偏好", "brain", "请记住：以后用中文简洁地回答我。"),
        ("安排今天", "checklist", "帮我安排今天的工作：先问我有哪些事，再排出先后顺序。"),
      ]
    }
    return [
      ("了解项目", "map", "介绍一下这个项目：它做什么、代码怎么组织、从哪里开始读？"),
      ("找出问题", "ladybug", "检查最近的改动，找出可能的 bug，先说明原因，不要直接修改。"),
      ("补充测试", "checklist", "找出缺少测试的核心逻辑，先列出建议的测试，等我确认后再写。"),
    ]
  }

  var body: some View {
    GeometryReader { page in
      ScrollView {
        VStack(spacing: 22) {
          VStack(spacing: 10) {
            if let shown = workspace.selectedAgent?.agent {
              AgentAvatar(agent: shown, size: 44)
                .id(shown)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
            Text(heading).font(Typo.title)
            Text(explanation)
              .font(Typo.ui)
              .foregroundStyle(Palette.text2)
              .multilineTextAlignment(.center)
          }
          if bot == nil { setup }
          if kind == .research {
            ResearchStart(workspace: workspace)
          } else {
            HStack(spacing: 8) {
              ForEach(examples, id: \.title) { example in
                Button {
                  workspace.draft = example.prompt
                  workspace.focusRequest += 1
                } label: {
                  Label(example.title, systemImage: example.symbol)
                }
                .buttonStyle(.loom(small: true))
                .help(example.prompt)
              }
            }
          }
          if bot == nil && !recent.isEmpty { history }
        }
        .frame(maxWidth: kind == .research ? 600 : 520)
        .padding(24)
        // At least the page's height, to center it; taller content still scrolls from its top.
        .frame(maxWidth: .infinity, minHeight: page.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  /// The one thing to do first, when something is missing.
  @ViewBuilder private var setup: some View {
    if workspace.userProjects.isEmpty {
      notice(
        "folder", kind == .chat ? "先选择一个项目文件夹，Agent 会在里面工作。" : "选择一个项目文件夹，报告就能引用其中的源码。"
      ) {
        Button("打开项目文件夹…") { workspace.addProject() }
          .buttonStyle(.loom(.primary, small: true))
          .accessibilityIdentifier("empty-open-project")
      }
    }
    if workspace.loomNeedsProvider {
      notice("key.horizontal", "Loom Agent 直接调用模型 API，先添加一个服务商的 API Key 或本机中转地址。") {
        Button("添加服务商") { workspace.openSettings(.providers) }
          .buttonStyle(.loom(.primary, small: true))
          .accessibilityIdentifier("loom-add-provider")
      }
    } else if workspace.selectedAgent?.available == false {
      notice("shippingbox", "\(workspace.agent.name) 现在不能使用。检查它的安装，或在下方换一个 Agent。") {
        Button("检查设置") { workspace.openSettings(.agents) }.buttonStyle(.loom(small: true))
      }
    }
  }

  private func notice<Action: View>(
    _ symbol: String, _ text: String, @ViewBuilder action: () -> Action
  ) -> some View {
    HStack(spacing: 10) {
      Image(systemName: symbol).foregroundStyle(Palette.accent)
      Text(text).font(Typo.ui).foregroundStyle(Palette.text)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 8)
      action()
    }
    .padding(12)
    .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: Theme.corner))
  }

  private var history: some View {
    VStack(alignment: .leading, spacing: 4) {
      SectionLabel(text: kind == .chat ? "继续最近的对话" : "继续最近的研究").padding(.leading, 10)
      ForEach(recent) { item in
        Button { workspace.select(item.id) } label: {
          HStack(spacing: 8) {
            AgentBadge(agent: item.agent, size: 14)
            Text(item.title.isEmpty ? "未命名" : item.title).lineLimit(1)
            Spacer(minLength: 12)
            Text(
              [
                workspace.projectLabel(item.project),
                item.updated.map { RelativeTime.short($0) },
              ].compactMap { $0 }.joined(separator: " · ")
            )
            .font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1)
          }
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityIdentifier("recent-" + item.id)
      }
    }
  }
}
