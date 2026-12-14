import AppKit
import LoomCore
import SwiftUI

/// Small helpers shared by several features.

/// Copy text to the general pasteboard.
func copyToPasteboard(_ text: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
