import LoomCore
import SwiftUI

/// One question-and-answer turn in the Chat transcript.

/// A question bubble followed by the agent's answer.
struct ChatTurn: View {
  @ObservedObject var workspace: Workspace
  let snapshot: TurnSnapshot
  private var turn: Turn { snapshot.turn }
  @State private var showTools = false
  @State private var hovering = false
  private var agent: Agent { workspace.item?.agent ?? workspace.agent }
  var body: some View {
    let tools = ToolActivitySummary(snapshot)
    let running = turn.status == "running"
    let waiting = running && turn.id == workspace.turns.last?.id && !workspace.currentApprovals.isEmpty
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Spacer(minLength: 96)
        QuestionBubble(turn: turn)
      }
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          AgentAvatar(agent: agent, size: 22)
          Text(agent.name).font(Typo.uiMedium).foregroundStyle(agent.tint)
          if snapshot.legacy && !tools.entries.isEmpty { ToolActivity(tools: tools, open: $showTools) }
          Spacer(minLength: 0)
        }
        // The header names the model; a turn repeats it only when something differs.
        if let attempt = turn.attempt, attempt.modelChanged || differs(attempt) {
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
        ForEach(TurnSegment.build(snapshot.blocks)) { segment in
          switch segment {
          case .text(_, let text): AnswerText(text: text)
          case .tools(_, let items): ToolGroup(items: items)
          // The line below already says so while the approval is open.
          case .notice(_, "等待审批") where waiting: EmptyView()
          case .notice(_, let notice):
            Text(notice).font(Typo.caption).foregroundStyle(Palette.text2)
              .textSelection(.enabled).padding(.leading, 8)
              .overlay(alignment: .leading) { Rectangle().fill(Palette.lineStrong).frame(width: 2) }
          }
        }
        if let changes = turn.changes, changes.files > 0 || changes.overlap {
          TurnReviewRow(workspace: workspace, turn: turn, summary: changes)
        }
        if running && (turn.answer.isEmpty || waiting) {
          Thinking(agent: agent, activity: snapshot.tools.last(where: { $0.state == .running }).map {
            [$0.title, $0.target].compactMap { $0 }.joined(separator: " ")
          },
            since: turn.metrics?.started, waiting: waiting)
        }
        let last = turn.id == workspace.turns.last?.id
        TurnFooter(workspace: workspace, turn: turn, isLast: last, showsUsage: last || hovering,
          showsRunning: !turn.answer.isEmpty && !waiting)
      }
    }
    .contentShape(Rectangle())
    .onHover { hovering = $0 }
  }

  /// The agent answered with another model than the one asked for.
  private func differs(_ attempt: TurnAttempt) -> Bool {
    guard let asked = attempt.requestedModel, let got = attempt.reportedModel else { return false }
    // "sonnet" answered by "claude-sonnet-5" is the same choice.
    return !got.localizedCaseInsensitiveContains(asked) && !asked.localizedCaseInsensitiveContains(got)
  }
}
