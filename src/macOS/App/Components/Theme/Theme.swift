import AppKit
import LoomCore
import SwiftUI

// MARK: - Tokens

/// Loom's own light/dark palette. Views use these instead of system accent and materials
/// so every page shares one look.
enum Palette {
  static let canvas = dynamic(0xFBFBF9, 0x17181B)
  static let sidebar = dynamic(0xF1F0EC, 0x101114)
  static let surface = dynamic(0xFFFFFF, 0x1F2025)
  static let elevated = dynamic(0xFFFFFF, 0x26272D)
  static let sunken = dynamic(0xF3F2EF, 0x131417)
  static let selected = dynamic(0xFFFFFF, 0x2A2B32)
  static let line = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.08)
  static let lineStrong = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.14)
  static let hover = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.05)
  static let text = dynamic(0x1C1C1F, 0xECECEF)
  static let text2 = dynamic(0x66666D, 0xA3A3AB)
  static let text3 = dynamic(0x9B9BA2, 0x6C6C75)
  /// A muted periwinkle: calm enough for large fills, still clear on text and toggles.
  static let accent = dynamic(0x5A5FA6, 0x9DA1D6)
  static let accentSoft = dynamic(0x5A5FA6, 0x9DA1D6, lightAlpha: 0.1, darkAlpha: 0.15)
  static let success = dynamic(0x2F9E62, 0x4CC38A)
  static let warning = dynamic(0xC97A22, 0xF0A04B)
  static let danger = dynamic(0xD14343, 0xF06A6A)
  static let userBubble = dynamic(0xEDEEF4, 0x282A36)

  static func dynamic(
    _ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1
  ) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let value = isDark ? dark : light
        return NSColor(
          srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
          blue: CGFloat(value & 0xFF) / 255, alpha: isDark ? darkAlpha : lightAlpha)
      })
  }
}

/// Text styles. Interface text follows the chosen interface font (Fira Code by default), code
/// follows the code font; both follow the text size. See Fonts.swift.
enum Typo {
  static var title: Font { FontSettings.interfaceFont(19, .semibold) }
  static var heading: Font { FontSettings.interfaceFont(15, .semibold) }
  static var section: Font { FontSettings.interfaceFont(12, .semibold) }
  static var body: Font { FontSettings.interfaceFont(14, .regular) }
  static var ui: Font { FontSettings.interfaceFont(13, .regular) }
  static var uiMedium: Font { FontSettings.interfaceFont(13, .medium) }
  static var caption: Font { FontSettings.interfaceFont(11.5, .regular) }
  static var mono: Font { FontSettings.codeFont(12.5) }
  static var monoSmall: Font { FontSettings.codeFont(11.5) }
}

enum Theme {
  static let readingWidth: CGFloat = 720
  static let reportWidth: CGFloat = 680
  static let corner: CGFloat = 8
  static let cardCorner: CGFloat = 12
  static let inputCorner: CGFloat = 14
  static let control: CGFloat = 28
}

/// Light, dark, or whatever the Mac uses.
enum AppearanceMode: String, CaseIterable {
  case system, light, dark
  // No dots, for the same reason as the font keys.
  static let key = "appearanceMode"
  var title: String {
    switch self {
    case .system: "跟随系统"
    case .light: "浅色"
    case .dark: "深色"
    }
  }
  @MainActor func apply() {
    NSApp.appearance =
      switch self {
      case .system: nil
      case .light: NSAppearance(named: .aqua)
      case .dark: NSAppearance(named: .darkAqua)
      }
  }
}

// MARK: - Domain styling

extension Kind {
  var title: String { self == .chat ? "Chat" : "Research" }
  var symbol: String { self == .chat ? "bubble.left.and.bubble.right" : "doc.text.magnifyingglass" }
  var newTitle: String { self == .chat ? "新对话" : "新研究" }
}

// MARK: - Buttons
