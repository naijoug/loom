import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// Terminal palette: background, foreground, per-agent caret and selection colors.

/// Fixed dark palette for the terminal itself, the same in light and dark mode.
enum TerminalColors {
  static let background = NSColor(red: 0x13 / 255, green: 0x14 / 255, blue: 0x17 / 255, alpha: 1)
  static let foreground = NSColor(red: 0xE4 / 255, green: 0xE4 / 255, blue: 0xE8 / 255, alpha: 1)
  /// Cursor in the agent's colour (dark-background variant).
  static func caret(_ agent: String) -> NSColor {
    let value: UInt32 =
      switch Agent(rawValue: agent) {
      case .claude: 0xE8906E
      case .codex: 0x8FA3FF
      case .opencode: 0xD6D6DB
      case .acp: 0x52D2C4
      case .loom, nil: 0x8B8BF5
      }
    return NSColor(
      srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255, alpha: 1)
  }
  static let selection = NSColor(red: 0x8B / 255, green: 0x8B / 255, blue: 0xF5 / 255, alpha: 0.32)
}
