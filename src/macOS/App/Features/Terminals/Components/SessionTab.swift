import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// A tab in the terminal tab bar.

struct SessionTab: View {
  let session: TerminalInfo
  let label: String
  let tint: SwiftUI.Color
  var body: some View {
    HStack(spacing: 7) {
      PulseDot(
        tint: tint, size: 7,
        active: session.exitCode == nil && ["working", "unknown", "blocked"].contains(session.status))
      if let agent = Agent(rawValue: session.agent) {
        AgentBadge(agent: agent, size: 14)
      }
      Text(Agent(rawValue: session.agent)?.name ?? session.agent)
        .font(Typo.uiMedium)
        .foregroundStyle(Palette.text)
      Text(URL(fileURLWithPath: session.directory).lastPathComponent + (session.login ? " · 登录" : ""))
        .font(Typo.caption)
        .foregroundStyle(Palette.text3)
    }
    .lineLimit(1)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      (Agent(rawValue: session.agent)?.name ?? session.agent) + " "
        + URL(fileURLWithPath: session.directory).lastPathComponent + " " + label)
  }
}

struct TabButtonStyle: ButtonStyle {
  let selected: Bool
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, selected: selected)
  }
  private struct Styled: View {
    let configuration: ButtonStyleConfiguration
    let selected: Bool
    @State private var hovering = false
    var body: some View {
      configuration.label
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(
          selected ? Palette.selected : hovering ? Palette.hover : .clear,
          in: RoundedRectangle(cornerRadius: Theme.corner)
        )
        .overlay(
          RoundedRectangle(cornerRadius: Theme.corner)
            .strokeBorder(selected ? Palette.lineStrong : .clear, lineWidth: 1)
        )
        .shadow(color: .black.opacity(selected ? 0.06 : 0), radius: 2, y: 1)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
  }
}
