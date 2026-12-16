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
  /// Text on a filled `primary` button.
  var onPrimary: Color = .white

  var fill: LinearGradient {
    LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  /// Neutral Loom skin for pages without an agent.
  static let loom = AgentSkin(
    primary: Palette.accent, soft: Palette.accentSoft, bubble: Palette.userBubble,
    gradient: [hex(0x8387C6), hex(0x5A5E9C)], ink: .white, glyph: .loom)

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
    ink: hex(0xF2F2F4), glyph: .block, onPrimary: dynamic(0xFFFFFF, 0x1D1D21))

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
  /// One theme for the whole app: controls, bubbles and highlights use Loom's accent whatever
  /// the agent. Only the agent's icon keeps its own colours (`iconSkin`).
  var skin: AgentSkin { .loom }
  var tint: Color { Palette.accent }

  /// Colours and glyph of the agent's icon tile.
  var iconSkin: AgentSkin {
    switch self {
    case .claude: .claude
    case .codex: .codex
    case .opencode: .opencode
    case .acp: .acp
    case .loom: .loom
    }
  }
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

extension Workspace {
  /// Agent of the open conversation, or the one chosen for a new conversation.
  var activeAgent: Agent { item?.agent ?? agent }
}
