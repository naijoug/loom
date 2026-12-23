import AppKit
import LoomCore
import SwiftUI

/// One research report in the transcript, with its citations.

/// One question of a research and its report.
struct ReportSection: View {
  @ObservedObject var workspace: Workspace
  let index: Int
  let snapshot: TurnSnapshot
  private var turn: Turn { snapshot.turn }
  let refs: [Citation]
  let firstNumber: Int
  let isLast: Bool
  @State private var showTools = false
  private var agent: Agent { workspace.item?.agent ?? workspace.agent }
  var body: some View {
    let tools = ToolActivitySummary(snapshot)
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text("Q\(index)")
          .font(Typo.monoSmall.weight(.bold))
          .foregroundStyle(agent.tint)
          .padding(.horizontal, 6)
          .frame(height: 20)
          .background(agent.skin.soft, in: RoundedRectangle(cornerRadius: 5))
        Text(turn.question)
          .font(Typo.heading)
          .lineSpacing(3)
          .textSelection(.enabled)
      }
      HStack(spacing: 8) {
        AgentAvatar(agent: agent, size: 18)
        Text(agent.name).font(Typo.caption.weight(.medium)).foregroundStyle(agent.tint)
        if snapshot.legacy && !tools.entries.isEmpty { ToolActivity(tools: tools, open: $showTools) }
        Spacer(minLength: 0)
      }
      if showTools && snapshot.legacy { ToolList(tools: tools.entries) }
      if !snapshot.legacy {
        // Research reports cite sources rather than narrate steps, so all tools form one group.
        let items = TurnSegment.build(snapshot.blocks).flatMap { segment -> [ToolItem] in
          if case .tools(_, let items) = segment { return items }
          return []
        }
        if !items.isEmpty { ToolGroup(items: items) }
      }
      if turn.answer.isEmpty && turn.status == "running" { Thinking(agent: agent, activity: tools.entries.last, since: turn.metrics?.started) }
      if !turn.answer.isEmpty {
        AnswerText(text: turn.answer) { url in
          if let ref = refs.first(where: { $0.matches(url) }) {
            workspace.openSource(turn, ref)
          } else {
            workspace.source = SourcePreview(
              turn: turn.id, citation: nil, title: url.absoluteString, text: "这条引用未通过校验。",
              failed: true)
          }
        }
      }
      if !refs.isEmpty {
        VStack(alignment: .leading, spacing: 2) {
          SectionLabel(text: "引用 · \(refs.count)").padding(.bottom, 4)
          ForEach(Array(refs.enumerated()), id: \.element.id) { offset, ref in
            CitationRow(
              number: firstNumber + offset, ref: ref,
              active: workspace.source?.turn == turn.id && workspace.source?.title == ref.id
            ) { workspace.openSource(turn, ref) }
            .accessibilityLabel(ref.id)
          }
        }
        .padding(10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.line, lineWidth: 1))
      }
      TurnFooter(workspace: workspace, turn: turn, isLast: isLast, showsRunning: !turn.answer.isEmpty)
    }
  }
}
