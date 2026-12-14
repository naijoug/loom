import LoomCore
import SwiftUI

/// Live "thinking" indicator with elapsed time while an agent works on a turn.

/// Live mark before the first words arrive: agent-coloured dots, a shimmering label,
/// the latest tool call and the time spent so far.
struct Thinking: View {
  let agent: Agent
  var activity: String? = nil
  /// When the daemon started the turn, so the timer survives reopening the conversation.
  var since: Double? = nil
  @State private var appeared = Date()
  private var started: Date { since.map { Date(timeIntervalSince1970: $0) } ?? appeared }

  var body: some View {
    HStack(spacing: 10) {
      RunningDots(tint: agent.tint, size: 5.5)
      ShimmerText(
        text: activity.map { "正在执行 · " + $0 } ?? "正在思考", base: Palette.text3,
        highlight: agent.tint
      )
      .lineLimit(1)
      .truncationMode(.middle)
      TimelineView(.periodic(from: started, by: 1)) { context in
        Text(elapsed(context.date))
          .font(Typo.monoSmall)
          .foregroundStyle(Palette.text3)
          .monospacedDigit()
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 30)
    .background(agent.tint.opacity(0.07), in: Capsule())
    .overlay(Capsule().strokeBorder(agent.tint.opacity(0.16), lineWidth: 1))
    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(activity.map { "正在执行 " + $0 } ?? "正在思考")
  }

  private func elapsed(_ now: Date) -> String {
    let s = max(0, Int(now.timeIntervalSince(started)))
    return s < 60 ? "\(s)s" : "\(s / 60)m \(s % 60)s"
  }
}
