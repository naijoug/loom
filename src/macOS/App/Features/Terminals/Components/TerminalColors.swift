import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// Terminal palette: background, foreground, per-agent caret and selection colors.

/// Fixed dark palette for the terminal itself, the same in light and dark mode.
enum TerminalColors {
  static let background = NSColor(red: 0x13 / 255, green: 0x14 / 255, blue: 0x17 / 255, alpha: 1)
  static let foreground = NSColor(red: 0xE4 / 255, green: 0xE4 / 255, blue: 0xE8 / 255, alpha: 1)
  /// Cursor colour: Loom's accent for every agent.
  static func caret(_ agent: String) -> NSColor {
    // One accent for every agent; the agent's icon already tells them apart.
    NSColor(srgbRed: 0x8B / 255, green: 0x8B / 255, blue: 0xF5 / 255, alpha: 1)
  }
  static let selection = NSColor(red: 0x8B / 255, green: 0x8B / 255, blue: 0xF5 / 255, alpha: 0.32)
}
