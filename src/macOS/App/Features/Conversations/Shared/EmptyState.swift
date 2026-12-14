import LoomCore
import SwiftUI

/// What a Chat or Research page shows before the first question.

/// Start of a new conversation: the chosen agent's icon and the agents to pick from.
struct EmptyState: View {
  @ObservedObject var workspace: Workspace
  private var kind: Kind { workspace.kind }
  var body: some View {
    VStack(spacing: 18) {
      if workspace.selectedAgent != nil {
        AgentAvatar(agent: workspace.agent, size: 64)
          .id(workspace.agent)
          .transition(.scale(scale: 0.85).combined(with: .opacity))
      } else {
        Image(systemName: kind == .chat ? "bubble.left.and.text.bubble.right" : "doc.text.magnifyingglass")
          .font(.system(size: 26, weight: .medium))
          .foregroundStyle(Palette.accent)
          .frame(width: 64, height: 64)
          .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 18))
      }
      VStack(spacing: 6) {
        Text(kind == .chat ? "开始一段对话" : "提出一个研究问题").font(Typo.title)
        Text(
          kind == .chat
            ? "Agent 在所选项目中工作。遇到编辑文件、运行命令等操作时，\n按输入框左下角的权限决定：问我、自动审核或全部授权。"
            : "Agent 只读取项目内容，生成一份可对照源码阅读的报告。\n报告中的每处引用都会重新校验文件与行号。"
        )
        .font(Typo.ui)
        .foregroundStyle(Palette.text2)
        .multilineTextAlignment(.center)
        .lineSpacing(3)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(24)
  }
}
