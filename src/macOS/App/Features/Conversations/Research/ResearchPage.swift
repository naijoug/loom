import AppKit
import LoomCore
import SwiftUI

/// Research reads like a report next to its sources: questions and reports on the left,
/// the verified source lines of the selected reference on the right.
struct ResearchPage: View {
  @ObservedObject var workspace: Workspace
  @State private var citations = [String: [Citation]]()
  @State private var ratio: CGFloat = 0.56
  private var loadKey: String {
    (workspace.selected ?? "") + workspace.turns.map { $0.id + $0.status }.joined()
  }
  var body: some View {
    VStack(spacing: 0) {
      ConversationHeader(workspace: workspace)
      if workspace.turns.isEmpty, let id = workspace.selected, let question = workspace.starting[id] {
        ScrollView {
          StartingTurn(question: question, agent: workspace.activeAgent, research: true)
            .frame(maxWidth: Theme.reportWidth)
            .padding(.horizontal, 36).padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
        ComposerDock(workspace: workspace, width: Theme.reportWidth)
      } else if workspace.turns.isEmpty {
        EmptyState(workspace: workspace)
        ComposerDock(workspace: workspace, width: Theme.reportWidth)
      } else {
        GeometryReader { geo in
          HStack(spacing: 0) {
            VStack(spacing: 0) {
              report
              ComposerDock(workspace: workspace, width: Theme.reportWidth)
            }
            .frame(width: max(420, min(geo.size.width - 320, geo.size.width * ratio)))
            SplitHandle(ratio: $ratio, total: geo.size.width)
            SourcePane(workspace: workspace, citations: citations)
              .frame(maxWidth: .infinity)
          }
        }
      }
    }
    .environment(\.agentSkin, workspace.activeAgent.skin)
    .task(id: loadKey) { load() }
  }

  private func load() {
    guard let db = workspace.db else { return }
    var next = [String: [Citation]]()
    for turn in workspace.turns { next[turn.id] = (try? db.citations(turn.id)) ?? [] }
    citations = next
  }

  private var report: some View {
    ScrollToBottom(workspace: workspace) {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(Array(workspace.turns.enumerated()), id: \.element.id) { index, turn in
          if index > 0 {
            Rectangle().fill(Palette.line).frame(height: 1).padding(.vertical, 28)
          }
          ReportSection(
            workspace: workspace, index: index + 1, snapshot: workspace.timelines[index],
            refs: citations[turn.id] ?? [],
            firstNumber: workspace.turns.prefix(index).reduce(1) { $0 + (citations[$1.id]?.count ?? 0) },
            isLast: index == workspace.turns.count - 1)
          .id(turn.id)
          .trackTranscriptTurn(turn.id)
        }
      }
      .frame(maxWidth: Theme.reportWidth)
      .padding(.horizontal, 36)
      .padding(.vertical, 28)
      .frame(maxWidth: .infinity)
    }
  }
}
