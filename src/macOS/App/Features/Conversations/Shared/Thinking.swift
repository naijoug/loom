import LoomCore
import SwiftUI

/// Live "thinking" indicator with elapsed time while an agent works on a turn.

/// The question just sent, until loomd's history includes it.
struct StartingTurn: View {
  let question: String
  let agent: Agent
  var research = false
  @Environment(\.agentSkin) private var skin
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if research {
        let asked = ResearchBrief.parse(question)
        Text(asked.question).font(Typo.heading).lineSpacing(3).textSelection(.enabled)
        BriefChips(brief: asked.brief)
      } else {
        HStack {
          Spacer(minLength: 96)
          Text(question).font(Typo.body).lineSpacing(3).textSelection(.enabled)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(skin.bubble, in: RoundedRectangle(cornerRadius: 14))
        }
      }
      Thinking(agent: agent, activity: nil)
    }
    .accessibilityIdentifier("starting-turn")
  }
}

/// Live mark before the first words arrive: agent-coloured dots, a shimmering label,
/// the latest tool call and the time spent so far.
struct Thinking: View {
  let agent: Agent
  var activity: String? = nil
  /// When the daemon started the turn, so the timer survives reopening the conversation.
  var since: Double? = nil
  /// The agent asked for permission and does nothing until the user answers.
  var waiting = false
  @State private var appeared = Date()
  private var label: String {
    waiting ? "等待你批准" : activity.map { "正在执行 · " + $0 } ?? "正在思考"
  }
  private var started: Date { since.map { Date(timeIntervalSince1970: $0) } ?? appeared }

  var body: some View {
    HStack(spacing: 10) {
      RunningDots(tint: agent.tint, size: 5.5)
      ShimmerText(
        text: label, base: Palette.text3, highlight: agent.tint
      )
      .lineLimit(1)
      .truncationMode(.middle)
      if !waiting {
        TimelineView(.periodic(from: started, by: 1)) { context in
          Text(elapsed(context.date))
            .font(Typo.monoSmall)
            .foregroundStyle(Palette.text3)
            .monospacedDigit()
        }
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 30)
    .background(agent.tint.opacity(0.07), in: Capsule())
    .overlay(Capsule().strokeBorder(agent.tint.opacity(0.16), lineWidth: 1))
    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
  }

  private func elapsed(_ now: Date) -> String {
    let s = max(0, Int(now.timeIntervalSince(started)))
    return s < 60 ? "\(s)s" : "\(s / 60)m \(s % 60)s"
  }
}
