import LoomCore
import SwiftUI

/// Chat: one reading column of questions and answers with the composer below.
struct ChatPage: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    VStack(spacing: 0) {
      ConversationHeader(workspace: workspace)
      if workspace.turns.isEmpty, let id = workspace.selected, let question = workspace.starting[id] {
        ScrollView {
          StartingTurn(question: question, agent: workspace.activeAgent)
            .frame(maxWidth: Theme.readingWidth)
            .padding(.horizontal, 32).padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
      } else if workspace.turns.isEmpty {
        EmptyState(workspace: workspace)
      } else {
        ScrollToBottom(workspace: workspace) {
          LazyVStack(alignment: .leading, spacing: 28) {
            if workspace.olderBoundary != nil {
              Button(workspace.loadingOlder ? "正在加载…" : "加载更早的消息") { workspace.loadOlder() }
                .buttonStyle(.loom(small: true))
                .disabled(workspace.loadingOlder)
                .accessibilityIdentifier("load-earlier")
                .frame(maxWidth: .infinity)
            }
            ForEach(workspace.timelines, id: \.turn.id) { snapshot in
              ChatTurn(workspace: workspace, snapshot: snapshot)
                .id(snapshot.turn.id)
                .trackTranscriptTurn(
                  snapshot.turn.id, revealed: workspace.revealedTurn == snapshot.turn.id)
            }
            if workspace.recoveringTimeline {
              Label("正在重新连接…", systemImage: "arrow.triangle.2.circlepath")
                .font(Typo.caption).foregroundStyle(Palette.text2)
            }
          }
          .frame(maxWidth: Theme.readingWidth)
          .padding(.horizontal, 32)
          .padding(.vertical, 28)
          .frame(maxWidth: .infinity)
        }
      }
      ComposerDock(workspace: workspace, width: Theme.readingWidth)
    }
    .environment(\.agentSkin, workspace.activeAgent.skin)
  }
}
