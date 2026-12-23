import AppKit
import LoomCore
import SwiftUI

/// Research reads like a report. Opening a reference puts its verified source lines next to the
/// report, or over it when the window is too narrow for both.
struct ResearchPage: View {
  @ObservedObject var workspace: Workspace
  @State private var citations = [String: [Citation]]()
  @State private var ratio: CGFloat = 1 / WindowLayout.golden
  private static let outlineWidth: CGFloat = 210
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
          let open = workspace.source != nil
          let wide = geo.size.width >= 780
          HStack(spacing: 0) {
            HStack(spacing: 0) {
              VStack(spacing: 0) {
                report
                ComposerDock(workspace: workspace, width: Theme.reportWidth)
              }
              // Beside the report only while the text keeps its full width.
              if !open && geo.size.width >= Theme.reportWidth + 72 + Self.outlineWidth
                && ReportOutline.isUseful(workspace.turns)
              {
                ReportOutline(workspace: workspace).frame(width: Self.outlineWidth)
              }
            }
            .frame(
              width: open && wide
                ? max(420, min(geo.size.width - 320, geo.size.width * ratio)) : geo.size.width)
            if open && wide {
              SplitHandle(ratio: $ratio, total: geo.size.width)
              SourcePane(workspace: workspace, citations: citations)
                .frame(maxWidth: .infinity)
            }
          }
          .overlay(alignment: .trailing) {
            if open && !wide {
              SourcePane(workspace: workspace, citations: citations)
                .frame(width: max(340, geo.size.width - 72))
                .overlay(alignment: .leading) { Rectangle().fill(Palette.line).frame(width: 1) }
                .shadow(color: .black.opacity(0.18), radius: 18, x: -4)
                .transition(.move(edge: .trailing))
            }
          }
          .clipped()
          .animation(.snappy(duration: 0.2), value: open)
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
        if workspace.olderBoundary != nil {
          Button(workspace.loadingOlder ? "正在加载…" : "加载更早的研究") { workspace.loadOlder() }
            .buttonStyle(.loom(small: true))
            .disabled(workspace.loadingOlder)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 28)
        }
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
          .trackTranscriptTurn(turn.id, revealed: workspace.revealedTurn == turn.id)
        }
      }
      .frame(maxWidth: Theme.reportWidth)
      .padding(.horizontal, 36)
      .padding(.vertical, 28)
      .frame(maxWidth: .infinity)
    }
  }
}
