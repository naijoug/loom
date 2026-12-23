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
    let asked = ResearchBrief.parse(turn.question)
    let content = ReportContent.of(turn.answer)
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text("Q\(index)")
          .font(Typo.monoSmall.weight(.bold))
          .foregroundStyle(agent.tint)
          .padding(.horizontal, 6)
          .frame(height: 20)
          .background(agent.skin.soft, in: RoundedRectangle(cornerRadius: 5))
        Text(asked.question)
          .font(Typo.heading)
          .lineSpacing(3)
          .textSelection(.enabled)
      }
      HStack(spacing: 8) {
        AgentAvatar(agent: agent, size: 18)
        Text(agent.name).font(Typo.caption.weight(.medium)).foregroundStyle(agent.tint)
        if snapshot.legacy && !tools.entries.isEmpty { ToolActivity(tools: tools, open: $showTools) }
        Spacer(minLength: 8)
        BriefChips(brief: asked.brief).fixedSize()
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
        AnswerText(
          text: content.text,
          onSource: { url in
            if let ref = refs.first(where: { $0.matches(url) }) {
              workspace.openSource(turn, ref)
            } else {
              workspace.source = SourcePreview(
                turn: turn.id, citation: nil, title: url.absoluteString, text: "这条引用未通过校验。",
                failed: true)
            }
          }, anchor: turn.id, onLink: { url in
            let slug = url.fragment()?.removingPercentEncoding
            if let heading = content.headings.first(where: { $0.slug == slug }) {
              workspace.revealedSection = ReportPlace(turn: turn.id, heading: heading.id)
            }
          })
      }
      if let library = content.library {
        LibraryCard(workspace: workspace, library: library, turn: turn)
      } else if content.pendingLibrary {
        if turn.status == "running" {
          Label("正在整理资料库…", systemImage: "books.vertical").font(Typo.ui).foregroundStyle(Palette.text2)
        } else {
          NoticeBanner(text: "这份回答里的资料库格式不完整，没有收进资料库。复制全文可以看到原始数据。") {}
        }
      }
      if turn.status != "running" {
        ReportSources(workspace: workspace, turn: turn, refs: refs, firstNumber: firstNumber, links: content.links)
      }
      if isLast && turn.status == "completed" && asked.brief.planFirst {
        PlanCard(workspace: workspace, turn: turn)
      }
      TurnFooter(workspace: workspace, turn: turn, isLast: isLast, showsRunning: !turn.answer.isEmpty)
    }
  }
}
