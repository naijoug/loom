import AppKit
import LoomCore
import SwiftUI

/// Views that draw an agent's identity: glyph, avatar, badge, tile, chip and skinned button.

/// Simplified marks drawn in a unit square; they evoke each agent without
/// reproducing its official logo.
struct AgentGlyph: Shape {
  let glyph: AgentSkin.Glyph
  func path(in rect: CGRect) -> Path {
    let s = min(rect.width, rect.height)
    let o = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
    var path = Path()
    switch glyph {
    case .spark:
      // Twelve kite-shaped rays of alternating length meeting at the centre.
      let c = p(0.5, 0.5)
      for i in 0..<12 {
        let a = CGFloat(i) * .pi / 6 - .pi / 2
        let outer = (i % 2 == 0 ? 0.5 : 0.4) * s
        let mid = 0.2 * s
        let w: CGFloat = 0.21
        path.move(to: c)
        path.addLine(to: CGPoint(x: c.x + cos(a - w) * mid, y: c.y + sin(a - w) * mid))
        path.addLine(to: CGPoint(x: c.x + cos(a) * outer, y: c.y + sin(a) * outer))
        path.addLine(to: CGPoint(x: c.x + cos(a + w) * mid, y: c.y + sin(a + w) * mid))
        path.closeSubpath()
      }
    case .prompt:
      var line = Path()
      line.move(to: p(0.16, 0.26))
      line.addLine(to: p(0.44, 0.5))
      line.addLine(to: p(0.16, 0.74))
      line.move(to: p(0.54, 0.76))
      line.addLine(to: p(0.86, 0.76))
      path = line.strokedPath(StrokeStyle(lineWidth: 0.13 * s, lineCap: .round, lineJoin: .round))
    case .block:
      var ring = Path()
      ring.addRoundedRect(
        in: CGRect(origin: p(0.14, 0.14), size: CGSize(width: 0.72 * s, height: 0.72 * s)),
        cornerSize: CGSize(width: 0.08 * s, height: 0.08 * s))
      path = ring.strokedPath(StrokeStyle(lineWidth: 0.13 * s))
      path.addRect(CGRect(origin: p(0.36, 0.48), size: CGSize(width: 0.28 * s, height: 0.2 * s)))
    case .nodes:
      let a = p(0.5, 0.2)
      let b = p(0.2, 0.76)
      let c = p(0.8, 0.76)
      var lines = Path()
      lines.move(to: a)
      lines.addLine(to: b)
      lines.addLine(to: c)
      lines.closeSubpath()
      path = lines.strokedPath(StrokeStyle(lineWidth: 0.09 * s, lineJoin: .round))
      for n in [a, b, c] {
        path.addEllipse(in: CGRect(x: n.x - 0.14 * s, y: n.y - 0.14 * s, width: 0.28 * s, height: 0.28 * s))
      }
    case .loom:
      // Three interlaced threads.
      var threads = Path()
      for y in [0.3, 0.5, 0.7] as [CGFloat] {
        threads.move(to: p(0.16, y))
        threads.addCurve(to: p(0.84, y), control1: p(0.4, y - 0.14), control2: p(0.6, y + 0.14))
      }
      path = threads.strokedPath(StrokeStyle(lineWidth: 0.1 * s, lineCap: .round))
    }
    return path
  }
}

// MARK: - Icons

/// Large agent icon: gradient tile, glossy top edge and the agent's glyph.
struct AgentAvatar: View {
  let agent: Agent
  var size: CGFloat = 22
  var body: some View { SkinTile(skin: agent.iconSkin, size: size) }
}

/// Small agent badge for rows, tabs and chips.
struct AgentBadge: View {
  let agent: Agent
  var size: CGFloat = 14
  var body: some View { SkinTile(skin: agent.iconSkin, size: size, glyphScale: 0.62, flat: true) }
}

struct SkinTile: View {
  let skin: AgentSkin
  var size: CGFloat
  var glyphScale: CGFloat = 0.56
  var flat = false
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: size * (flat ? 0.3 : 0.28), style: .continuous)
    ZStack {
      shape.fill(skin.fill)
      if !flat {
        shape.fill(
          LinearGradient(
            colors: [.white.opacity(0.24), .white.opacity(0)], startPoint: .top, endPoint: .center))
      }
      AgentGlyph(glyph: skin.glyph)
        .fill(skin.ink)
        .frame(width: size * glyphScale, height: size * glyphScale)
        .shadow(color: .black.opacity(flat ? 0 : 0.18), radius: size * 0.03, y: size * 0.02)
    }
    .frame(width: size, height: size)
    .overlay(shape.strokeBorder(.white.opacity(flat ? 0.08 : 0.14), lineWidth: 0.75))
    .shadow(color: .black.opacity(flat ? 0 : 0.12), radius: size * 0.08, y: size * 0.04)
    .accessibilityHidden(true)
  }
}

/// Filled button in the current agent's gradient.
struct SkinButtonStyle: ButtonStyle {
  var small = false
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, small: small)
  }
  private struct Styled: View {
    let configuration: ButtonStyleConfiguration
    let small: Bool
    @Environment(\.agentSkin) private var skin
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(small ? Typo.caption.weight(.semibold) : Typo.uiMedium)
        .foregroundStyle(skin.ink)
        .padding(.horizontal, small ? 10 : 14)
        .frame(height: small ? 24 : Theme.control)
        .background {
          RoundedRectangle(cornerRadius: small ? 6 : Theme.corner)
            .fill(enabled ? AnyShapeStyle(skin.fill) : AnyShapeStyle(Palette.text3.opacity(0.45)))
            .brightness(configuration.isPressed ? -0.08 : hovering ? 0.04 : 0)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
  }
}

extension ButtonStyle where Self == SkinButtonStyle {
  static func skin(small: Bool = false) -> SkinButtonStyle { SkinButtonStyle(small: small) }
}

/// Agent name with its badge, used in page headers.
struct AgentChip: View {
  let agent: Agent
  var body: some View {
    HStack(spacing: 5) {
      AgentBadge(agent: agent, size: 13)
      Text(agent.name).lineLimit(1)
    }
    .font(Typo.caption.weight(.medium))
    .foregroundStyle(Palette.text2)
    .padding(.leading, 4)
    .padding(.trailing, 7)
    .frame(height: 20)
    .background(Palette.hover, in: RoundedRectangle(cornerRadius: 5))
  }
}
