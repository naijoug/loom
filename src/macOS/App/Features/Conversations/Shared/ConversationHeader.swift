import LoomCore
import SwiftUI

/// Title bar of an open conversation: name, agent chip and project, shared by Chat and Research.

/// Title and metadata of the open conversation.
struct ConversationHeader: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    PageHeader(workspace: workspace, title: workspace.item?.title.nilIfEmpty ?? workspace.kind.newTitle) {
      if let item = workspace.item {
        HStack(spacing: 6) {
          AgentChip(agent: item.agent)
          MetaChip(text: workspace.projectName ?? "无项目", symbol: "folder")
          if let model = item.model { MetaChip(text: workspace.displayModel(model, agent: item.agent), symbol: "cpu") }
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
      if let bot = workspace.bot(for: workspace.item?.id) {
        BotHeaderActions(workspace: workspace, bot: bot)
      }
    }
  }
}
