import LoomCore
import SwiftUI

/// Contents of the open research: every question with its report's sections. It stands beside
/// the report when there is room.
struct ReportOutline: View {
  @ObservedObject var workspace: Workspace

  /// Worth showing once there is more than a screenful to move through.
  static func isUseful(_ turns: [Turn]) -> Bool {
    turns.count > 1 || turns.contains { ReportContent.of($0.answer).outline.count > 2 }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        ForEach(Array(workspace.turns.enumerated()), id: \.element.id) { index, turn in
          VStack(alignment: .leading, spacing: 1) {
            Button { workspace.revealedTurn = nil; workspace.revealedTurn = turn.id; clearTint(turn.id) } label: {
              Text(workspace.turns.count == 1 ? "目录" : "Q\(index + 1) · " + ResearchBrief.parse(turn.question).question)
                .font(Typo.caption.weight(.semibold)).foregroundStyle(Palette.text3).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 8).padding(.bottom, 4)
            ForEach(ReportContent.of(turn.answer).outline, id: \.heading.id) { item in
              OutlineRow(text: item.heading.text, depth: item.depth) {
                workspace.revealedSection = ReportPlace(turn: turn.id, heading: item.heading.id)
              }
            }
          }
        }
      }
      .padding(.vertical, 28)
      .padding(.trailing, 14)
    }
    .scrollIndicators(.never)
    .accessibilityIdentifier("report-outline")
  }

  private func clearTint(_ turn: String) {
    Task {
      try? await Task.sleep(for: .seconds(1))
      if workspace.revealedTurn == turn { workspace.revealedTurn = nil }
    }
  }
}

private struct OutlineRow: View {
  let text: String
  let depth: Int
  let action: () -> Void
  @State private var hovering = false
  var body: some View {
    Button(action: action) {
      Text(text)
        .font(Typo.caption)
        .foregroundStyle(hovering ? Palette.text : Palette.text2)
        .lineLimit(2).multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8 + CGFloat(depth) * 10).padding(.trailing, 6).padding(.vertical, 4)
        .background(hovering ? Palette.hover : .clear, in: RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
  }
}
