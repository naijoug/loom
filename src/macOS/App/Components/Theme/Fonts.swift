import AppKit
import CoreText
import SwiftUI

/// Font choices for the interface and for code, and the bundled Fira Code.
/// `Typo` reads these on every access; the window rebuilds its views when one changes.

enum InterfaceFont: String, CaseIterable {
  case fira, system
  var title: String { self == .fira ? "Fira Code" : "系统字体（SF Pro）" }
}

enum CodeFont: String, CaseIterable {
  case fira, sfMono, menlo
  var title: String {
    switch self {
    case .fira: "Fira Code"
    case .sfMono: "SF Mono"
    case .menlo: "Menlo"
    }
  }
}

enum TextSize: String, CaseIterable {
  case small, standard, large
  var title: String {
    switch self {
    case .small: "小"
    case .standard: "标准"
    case .large: "大"
    }
  }
  var scale: CGFloat {
    switch self {
    case .small: 0.92
    case .standard: 1
    case .large: 1.1
    }
  }
}

enum FontSettings {
  // No dots in these keys: @AppStorage observes UserDefaults with key-value observing, which
  // reads a dot as a key path and then fires on every change (an endless App body rebuild).
  static let interfaceKey = "fontInterface"
  static let codeKey = "fontCode"
  static let sizeKey = "fontSize"
  /// Fira Code is the default for both.
  static let defaultInterface = InterfaceFont.fira
  static let defaultCode = CodeFont.fira

  static var interface: InterfaceFont {
    UserDefaults.standard.string(forKey: interfaceKey).flatMap(InterfaceFont.init) ?? defaultInterface
  }
  static var code: CodeFont {
    UserDefaults.standard.string(forKey: codeKey).flatMap(CodeFont.init) ?? defaultCode
  }
  static var size: TextSize {
    UserDefaults.standard.string(forKey: sizeKey).flatMap(TextSize.init) ?? .standard
  }

  /// Fira Code ships in the app (SIL Open Font License, see Resources/Fonts/OFL.txt).
  static func registerBundledFonts() {
    let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
      + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [])
    let fira = urls.filter { $0.lastPathComponent.hasPrefix("FiraCode-") }
    guard !fira.isEmpty else { return }
    CTFontManagerRegisterFontURLs(fira as CFArray, .process, true, nil)
  }

  /// Fira Code is wider than SF Pro; a slightly smaller size keeps the same line length.
  static func interfaceFont(_ size: CGFloat, _ weight: Font.Weight) -> Font {
    let scaled = size * self.size.scale
    switch interface {
    case .fira: return .custom("Fira Code", size: scaled * 0.94).weight(weight)
    case .system: return .system(size: scaled, weight: weight)
    }
  }

  static func codeFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    let scaled = size * self.size.scale
    switch code {
    case .fira: return .custom("Fira Code", size: scaled).weight(weight)
    case .sfMono: return .system(size: scaled, weight: weight, design: .monospaced)
    case .menlo: return .custom("Menlo", size: scaled).weight(weight)
    }
  }

  /// The terminal's AppKit font.
  static func terminalFont(_ size: CGFloat) -> NSFont {
    let scaled = size * self.size.scale
    let name: String? =
      switch code {
      case .fira: "FiraCode-Regular"
      case .menlo: "Menlo-Regular"
      case .sfMono: nil
      }
    return name.flatMap { NSFont(name: $0, size: scaled) }
      ?? NSFont.monospacedSystemFont(ofSize: scaled, weight: .regular)
  }
}
