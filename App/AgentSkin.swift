import AppKit
import LoomCore
import SwiftUI

/// Colour skin and icon of one agent. Pages put the active agent's skin in the
/// environment so bubbles, buttons and highlights take that agent's colour.
struct AgentSkin {
  enum Glyph { case spark, prompt, block, nodes, loom }
  /// Text-safe accent, light and dark variants.
  let primary: Color
  /// Translucent fill for selected states and badges.
  let soft: Color
  /// Background of the user's message bubble.
  let bubble: Color
  /// Two stops of the icon tile, top-leading to bottom-trailing.
  let gradient: [Color]
  /// Colour of the glyph drawn on the tile.
  let ink: Color
  let glyph: Glyph

  var fill: LinearGradient {
    LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  /// Neutral Loom skin for pages without an agent.
  static let loom = AgentSkin(
    primary: Palette.accent, soft: Palette.accentSoft, bubble: Palette.userBubble,
    gradient: [hex(0x7171E6), hex(0x4F4FC4)], ink: .white, glyph: .loom)

  /// Claude: Anthropic's terracotta orange (#D97757).
  static let claude = AgentSkin(
    primary: dynamic(0xC2633F, 0xE8906E), soft: dynamic(0xD97757, 0xE8906E, 0.12, 0.16),
    bubble: dynamic(0xD97757, 0xD97757, 0.11, 0.2), gradient: [hex(0xE6906F), hex(0xC75F3A)],
    ink: .white, glyph: .spark)

  /// Codex: the blue-to-violet gradient of the Codex app icon.
  static let codex = AgentSkin(
    primary: dynamic(0x4A62E8, 0x8FA3FF), soft: dynamic(0x4F6BED, 0x8FA3FF, 0.11, 0.16),
    bubble: dynamic(0x4F6BED, 0x5B6FE8, 0.1, 0.22), gradient: [hex(0x4B92F7), hex(0x7A55EE)],
    ink: .white, glyph: .prompt)

  /// OpenCode: a single monochrome ink, lighter on dark backgrounds.
  static let opencode = AgentSkin(
    primary: dynamic(0x3F3F46, 0xD6D6DB), soft: dynamic(0x3F3F46, 0xD6D6DB, 0.09, 0.12),
    bubble: dynamic(0x3F3F46, 0xD6D6DB, 0.08, 0.12), gradient: [hex(0x4B4B53), hex(0x1D1D21)],
    ink: hex(0xF2F2F4), glyph: .block)

  /// Generic ACP launchers: teal.
  static let acp = AgentSkin(
    primary: dynamic(0x0E8A80, 0x52D2C4), soft: dynamic(0x0F8F86, 0x52D2C4, 0.11, 0.16),
    bubble: dynamic(0x0F8F86, 0x52D2C4, 0.1, 0.18), gradient: [hex(0x27BBAA), hex(0x0E6F8C)],
    ink: .white, glyph: .nodes)

  private static func hex(_ value: UInt32) -> Color {
    Color(
      red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255)
  }
  private static func dynamic(_ light: UInt32, _ dark: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1)
    -> Color
  {
    Palette.dynamic(light, dark, lightAlpha: la, darkAlpha: da)
  }
}

extension Agent {
  var skin: AgentSkin {
    switch self {
    case .claude: .claude
    case .codex: .codex
    case .opencode: .opencode
    case .acp: .acp
    }
  }
  var tint: Color { skin.primary }
}

private struct AgentSkinKey: EnvironmentKey {
  static let defaultValue = AgentSkin.loom
}

extension EnvironmentValues {
  var agentSkin: AgentSkin {
    get { self[AgentSkinKey.self] }
    set { self[AgentSkinKey.self] = newValue }
  }
}

// MARK: - Glyphs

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
  var body: some View { SkinTile(skin: agent.skin, size: size) }
}

/// Small agent badge for rows, tabs and chips.
struct AgentBadge: View {
  let agent: Agent
  var size: CGFloat = 14
  var body: some View { SkinTile(skin: agent.skin, size: size, glyphScale: 0.62, flat: true) }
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

extension Agent {
  /// Rendered badge for native menu items, which cannot host SwiftUI shapes.
  @MainActor var menuIcon: NSImage {
    if let cached = AgentIconCache.images[rawValue] { return cached }
    let renderer = ImageRenderer(content: AgentBadge(agent: self, size: 16))
    renderer.scale = 2
    let image = renderer.nsImage ?? NSImage()
    AgentIconCache.images[rawValue] = image
    return image
  }
}

@MainActor private enum AgentIconCache {
  static var images = [String: NSImage]()
}

// MARK: - Controls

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

/// Agent choice cards shown where the user picks who to talk to.
struct AgentPicker: View {
  let agents: [Agent]
  @Binding var selection: Agent
  var body: some View {
    HStack(spacing: 8) {
      ForEach(agents, id: \.self) { agent in
        let selected = agent == selection
        Button {
          withAnimation(.snappy(duration: 0.2)) { selection = agent }
        } label: {
          HStack(spacing: 8) {
            AgentAvatar(agent: agent, size: 22)
            Text(agent.name).font(Typo.uiMedium).foregroundStyle(selected ? agent.tint : Palette.text)
          }
          .padding(.leading, 6)
          .padding(.trailing, 12)
          .frame(height: 34)
          .background(
            selected ? agent.skin.soft : Palette.surface,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .strokeBorder(selected ? agent.tint.opacity(0.55) : Palette.line, lineWidth: selected ? 1.5 : 1)
          )
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(agent.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("pick-agent-" + agent.rawValue)
      }
    }
  }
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
    .foregroundStyle(agent.tint)
    .padding(.leading, 4)
    .padding(.trailing, 7)
    .frame(height: 20)
    .background(agent.skin.soft, in: RoundedRectangle(cornerRadius: 5))
  }
}

extension Workspace {
  /// Agent of the open conversation, or the one chosen for a new conversation.
  var activeAgent: Agent { item?.agent ?? agent }
}
