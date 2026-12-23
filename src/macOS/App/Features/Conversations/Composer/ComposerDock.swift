import LoomCore
import SwiftUI

/// Bottom dock that hosts the composer under a Chat or Research transcript.

/// Composer area pinned to the bottom of a page, with notices and approvals above it.
struct ComposerDock: View {
  @ObservedObject var workspace: Workspace
  let width: CGFloat
  var body: some View {
    VStack(spacing: 10) {
      // A new chat with an unconfigured Loom Agent already shows the provider prompt above.
      if workspace.selectedAgent?.available != true && !workspace.loomNeedsProvider {
        NoticeBanner(
          text: workspace.selectedAgent?.agent == .loom
            ? "Loom Agent 还没有可用的模型服务商。"
            : workspace.selected == nil
              ? (workspace.kind == .research
                ? "还没有支持只读 Research 的可用 Agent。" : "还没有可用的本机 Agent。")
              : "此会话的 Agent 已停用，或找不到可执行文件。",
          symbol: "info.circle.fill", tint: Palette.accent
        ) {
          Button("打开设置") {
            workspace.openSettings(workspace.selectedAgent?.agent == .loom ? .providers : .agents)
          }.buttonStyle(.loom(small: true))
        }
      }
      if let tree = workspace.project(workspace.currentProject), tree.worktree?.removed == true {
        NoticeBanner(
          text: tree.worktree?.gone == true
            ? "Worktree「\(tree.name)」和它的分支都已删除，这个对话只能查看。"
            : "Worktree「\(tree.name)」已移除，恢复后可以继续这个对话。",
          symbol: "arrow.triangle.branch",
          tint: Palette.accent
        ) {
          if tree.worktree?.gone != true {
            Button("恢复") { workspace.restoreWorktree(tree.id) }
              .buttonStyle(.loom(.primary, small: true))
              .accessibilityIdentifier("worktree-restore")
          }
        }
      }
      if let request = workspace.currentApprovals.first {
        ApprovalCard(workspace: workspace, request: request).id(request.id)
      } else if let other = workspace.pending.first {
        ApprovalLink(workspace: workspace, request: other)
      }
      if let task = workspace.draftTask { TaskDraftBanner(workspace: workspace, task: task) }
      Composer(workspace: workspace)
    }
    .frame(maxWidth: width + 16)
    .padding(.horizontal, 24)
    .padding(.top, 8)
    .padding(.bottom, 20)
    .frame(maxWidth: .infinity)
  }
}
