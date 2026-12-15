import AppKit
import LoomCore
import SwiftUI

/// Button styles shared by every page: primary/secondary buttons, icon buttons and list rows.

/// One button family for the whole app: same height, radius and type in every page.
struct LoomButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary, ghost, danger }
  var kind: Kind = .secondary
  var small = false
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, kind: kind, small: small)
  }
  private struct Styled: View {
    let configuration: Configuration
    let kind: Kind
    let small: Bool
    @Environment(\.isEnabled) private var enabled
    /// Primary buttons take the active agent's colour.
    @Environment(\.agentSkin) private var skin
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(small ? Typo.caption.weight(.medium) : Typo.uiMedium)
        .lineLimit(1)
        .foregroundStyle(foreground)
        .padding(.horizontal, small ? 9 : 12)
        .frame(height: small ? 24 : Theme.control)
        .background(background, in: RoundedRectangle(cornerRadius: small ? 6 : 7))
        .overlay {
          if kind == .secondary {
            RoundedRectangle(cornerRadius: small ? 6 : 7).strokeBorder(Palette.lineStrong, lineWidth: 1)
          }
        }
        .opacity(enabled ? 1 : 0.45)
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onHover { hovering = $0 && enabled }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
    private var foreground: Color {
      switch kind {
      case .primary: skin.onPrimary
      case .secondary: Palette.text
      case .ghost: hovering ? Palette.text : Palette.text2
      case .danger: Palette.danger
      }
    }
    private var background: Color {
      let pressed = configuration.isPressed
      switch kind {
      case .primary: return skin.primary.opacity(pressed ? 0.8 : hovering ? 0.9 : 1)
      case .secondary: return pressed ? Palette.hover : hovering ? Palette.hover : Palette.surface
      case .ghost: return pressed || hovering ? Palette.hover : .clear
      case .danger: return Palette.danger.opacity(pressed ? 0.18 : hovering ? 0.12 : 0.07)
      }
    }
  }
}

extension ButtonStyle where Self == LoomButtonStyle {
  static func loom(_ kind: LoomButtonStyle.Kind = .secondary, small: Bool = false) -> LoomButtonStyle {
    LoomButtonStyle(kind: kind, small: small)
  }
}

/// Square icon-only button with a hover fill.
struct IconButtonStyle: ButtonStyle {
  var size: CGFloat = 26
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, size: size)
  }
  private struct Styled: View {
    let configuration: Configuration
    let size: CGFloat
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(hovering ? Palette.text : Palette.text2)
        .frame(width: size, height: size)
        .background(
          configuration.isPressed || hovering ? Palette.hover : .clear,
          in: RoundedRectangle(cornerRadius: 6)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
  }
}

extension ButtonStyle where Self == IconButtonStyle {
  static var icon: IconButtonStyle { IconButtonStyle() }
}

/// Sidebar and list rows: full-width target, solid selected block, light hover.
struct RowButtonStyle: ButtonStyle {
  var selected = false
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, selected: selected)
  }
  private struct Styled: View {
    let configuration: Configuration
    let selected: Bool
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(Typo.ui)
        .foregroundStyle(selected ? Palette.text : Palette.text.opacity(0.88))
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
          RoundedRectangle(cornerRadius: 7)
            .fill(selected ? Palette.selected : (configuration.isPressed || hovering) ? Palette.hover : .clear)
            .shadow(color: .black.opacity(selected ? 0.06 : 0), radius: 1, y: 1)
        }
        .overlay {
          if selected { RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.line, lineWidth: 1) }
        }
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onHover { hovering = $0 }
    }
  }
}

// MARK: - Small components
