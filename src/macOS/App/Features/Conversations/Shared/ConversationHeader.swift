import LoomCore
import SwiftUI

/// Title bar of an open conversation, shared by Chat and Research: name, one line with the agent,
/// model, project and the worktree or branch it works on, then usage and the conversation's menu.
struct ConversationHeader: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    PageHeader(workspace: workspace, title: workspace.item?.title.nilIfEmpty ?? workspace.kind.newTitle) {
      if let item = workspace.item {
        HStack(spacing: 6) {
          HStack(spacing: 5) {
            AgentBadge(agent: item.agent, size: 13)
            Text(details(item)).lineLimit(1).truncationMode(.middle)
          }
          .help(workspace.projectPath ?? "")
          .accessibilityElement(children: .combine)
          if workspace.bot(for: item.id) == nil { CheckoutChip(workspace: workspace, project: item.project) }
          if let task = workspace.task(of: item.id) { TaskChip(workspace: workspace, task: task, conversation: item.id) }
        }
        .font(Typo.caption)
        .foregroundStyle(Palette.text2)
      } else {
        Text(workspace.kind == .chat ? "和 Agent 一起改代码、查问题" : "只读研究，每处引用都能对照源码")
          .font(Typo.caption)
          .foregroundStyle(Palette.text2)
      }
    } actions: {
      HStack(spacing: 6) {
        if let bot = workspace.bot(for: workspace.item?.id) {
          BotHeaderActions(workspace: workspace, bot: bot)
        }
        ProjectChangesButton(workspace: workspace)
        if let item = workspace.item {
          UsageSummary(turns: workspace.turns, earlier: workspace.earlierMetrics).id(item.id)
          if workspace.canManage(item) {
            Menu { ConversationMenu(workspace: workspace, item: item) } label: {
              Image(systemName: "ellipsis")
            }
            .menuStyle(.button).buttonStyle(.icon).menuIndicator(.hidden).fixedSize()
            .help("重命名、置顶、归档或删除")
            .accessibilityLabel("管理对话")
            .accessibilityIdentifier("conversation-menu")
          }
        }
      }
    }
  }

  private func details(_ item: Conversation) -> String {
    [
      item.agent.name, item.model.map { workspace.displayModel($0, agent: item.agent) },
      workspace.bot(for: item.id) == nil ? workspace.projectName ?? "无项目" : nil,
      item.archived == true ? "已归档" : nil,
    ].compactMap { $0 }.joined(separator: " · ")
  }
}
