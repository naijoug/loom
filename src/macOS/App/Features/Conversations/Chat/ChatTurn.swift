import LoomCore
import SwiftUI

/// One question-and-answer turn in the Chat transcript.

/// A question bubble followed by the agent's answer.
struct ChatTurn: View {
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
