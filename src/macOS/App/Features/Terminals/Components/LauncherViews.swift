import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// Pieces of the new-terminal launcher: agent tiles and directory rows.

struct LauncherIcon: View {
  var body: some View {
    Image(systemName: "apple.terminal")
      .font(.system(size: 22, weight: .medium))
      .foregroundStyle(Palette.accent)
      .frame(width: 52, height: 52)
      .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 14))
  }
}

struct AgentTile: View {
  let settings: LocalAgentSettings
  let selected: Bool
  @State private var hovering = false
  private var tint: SwiftUI.Color { settings.agent.tint }
  var body: some View {
    HStack(spacing: 10) {
      AgentAvatar(agent: settings.agent, size: 30)
      VStack(alignment: .leading, spacing: 2) {
        Text(settings.agent.name).font(Typo.uiMedium).foregroundStyle(Palette.text).lineLimit(1)
        Text(settings.resolvedPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "—")
          .font(Typo.monoSmall)
          .foregroundStyle(Palette.text3)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      selected ? settings.agent.skin.soft : hovering ? Palette.hover : Palette.surface,
      in: RoundedRectangle(cornerRadius: Theme.cardCorner)
    )
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner)
        .strokeBorder(selected ? tint.opacity(0.7) : Palette.line, lineWidth: selected ? 1.5 : 1)
    )
    .overlay(alignment: .topTrailing) {
      if selected {
        Image(systemName: "checkmark")
          .font(.system(size: 8.5, weight: .heavy))
          .foregroundStyle(settings.agent.skin.ink)
          .frame(width: 16, height: 16)
          .background(settings.agent.skin.fill, in: Circle())
          .offset(x: 5, y: -5)
          .transition(.scale.combined(with: .opacity))
      }
    }
    .shadow(color: selected ? tint.opacity(0.18) : .clear, radius: 8, y: 3)
    .contentShape(Rectangle())
    .onHover { hovering = $0 }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct DirectoryRow: View {
  let name: String
  let detail: String
  let symbol: String
  let selected: Bool
  let tint: SwiftUI.Color
  let action: () -> Void
  @State private var hovering = false
  var body: some View {
    Button(action: action) {
      HStack(spacing: 11) {
        Image(systemName: symbol).symbolVariant(selected ? .fill : .none)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(selected ? tint : Palette.text2)
          .frame(width: 28, height: 28)
          .background(
            selected ? tint.opacity(0.14) : Palette.hover, in: RoundedRectangle(cornerRadius: 7))
        VStack(alignment: .leading, spacing: 1) {
          Text(name).font(Typo.uiMedium).foregroundStyle(Palette.text).lineLimit(1)
          Text(detail)
            .font(Typo.monoSmall)
            .foregroundStyle(Palette.text3)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        Spacer(minLength: 8)
        if selected {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(tint)
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 6)
      .background(
        selected ? tint.opacity(0.08) : hovering ? Palette.hover : .clear,
        in: RoundedRectangle(cornerRadius: Theme.corner)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
