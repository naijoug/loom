import LoomCore
import SwiftUI

/// The user's message. Long ones, such as a pasted log or a failed check's output, start folded.
struct QuestionBubble: View {
  let turn: Turn
  @State private var expanded = false
  @Environment(\.agentSkin) private var skin
  private static let folded = 10

  var body: some View {
    let lines = turn.question.split(separator: "\n", omittingEmptySubsequences: false)
    let long = lines.count > Self.folded + 6 || turn.question.count > 1600
    VStack(alignment: .trailing, spacing: 4) {
      if turn.fixRound > 0 {
        Label("Loom 自动发送 · 第 \(turn.fixRound) 次修复", systemImage: "arrow.triangle.2.circlepath")
          .font(Typo.caption).foregroundStyle(Palette.text2)
          .accessibilityIdentifier("auto-fix")
      }
      Text(turn.question)
        .font(Typo.body)
        .lineSpacing(3)
        .lineLimit(long && !expanded ? Self.folded : nil)
        .textSelection(.enabled)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(skin.bubble, in: RoundedRectangle(cornerRadius: 14))
      if long {
        Button(expanded ? "收起" : "展开全部") { expanded.toggle() }
          .buttonStyle(.loom(.ghost, small: true))
      }
    }
  }
}
