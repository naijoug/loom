import LoomCore
import SwiftUI

/// Renders model output. Markdown is parsed into blocks and each block kind has its
/// own component: headings, nested and task lists, quotes, GitHub-style callouts,
/// tables, rules and code (with light syntax colouring, diffs and shell blocks).
/// Inline Markdown keeps native selection; web links open in the browser and
/// `loom-src` links go to `onSource`.
struct AnswerText: View {
  let text: String
  var onSource: ((URL) -> Void)? = nil
  /// Name of this document in the scroll view; its headings can then be scrolled to.
  var anchor: String? = nil
  /// Links that are neither web pages nor sources, such as `#section` or another note.
  var onLink: ((URL) -> Void)? = nil

  static func headingID(_ anchor: String, _ heading: Int) -> String { "\(anchor)#\(heading)" }

  var body: some View {
    MarkdownBlocks(blocks: Markdown.parse(text), anchor: anchor)
      .frame(maxWidth: .infinity, alignment: .leading)
      .environment(
        \.openURL,
        OpenURLAction { url in
          if url.scheme == "loom-src", let onSource {
            onSource(url)
            return .handled
          }
          if ["http", "https"].contains(url.scheme?.lowercased() ?? "") { return .systemAction }
          if url.scheme == nil, let onLink {
            onLink(url)
            return .handled
          }
          return .discarded
        })
  }
}

// MARK: - Model

extension MarkdownAlignment {
  var horizontalAlignment: HorizontalAlignment {
    switch self {
    case .leading: .leading
    case .center: .center
    case .trailing: .trailing
    }
  }
}

extension MarkdownCallout {
  var tint: Color {
    switch self {
    case .note: Palette.accent
    case .tip: Palette.success
    case .important: Color(red: 0.62, green: 0.4, blue: 0.9)
    case .warning: Palette.warning
    case .caution: Palette.danger
    }
  }
}

enum Markdown {
  typealias Block = MarkdownBlock
  typealias ListItem = MarkdownListItem
  typealias Callout = MarkdownCallout

  private static let inlineCache = BoundedCache<String, AttributedString>(
    maxEntries: 512, maxCost: 1_048_576)

  /// Parses Markdown blocks through LoomCore's bounded LRU parse cache.
  static func parse(_ text: String) -> [Block] {
    MarkdownParseCache.shared.parse(text)
  }

  // MARK: Inline

  /// Inline Markdown with styled code spans and links, cached across streaming re-renders.
  static func inline(_ value: String) -> AttributedString {
    let fontKey =
      (UserDefaults.standard.string(forKey: FontSettings.codeKey) ?? "")
      + "|" + (UserDefaults.standard.string(forKey: FontSettings.sizeKey) ?? "")
    let cacheKey = fontKey + "\0" + value
    return inlineCache.getOrInsert(cacheKey, cost: max(1, cacheKey.utf8.count)) {
      var text =
        (try? AttributedString(
          markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(value)
      for run in text.runs {
        if let intent = run.inlinePresentationIntent, intent.contains(.code) {
          text[run.range].font = Typo.mono
          text[run.range].foregroundColor = Syntax.inlineCode
          text[run.range].backgroundColor = Syntax.inlineCodeBackground
        }
        if run.link != nil {
          text[run.range].foregroundColor = Palette.accent
        }
      }
      return text
    }
  }
}

// MARK: - Views
