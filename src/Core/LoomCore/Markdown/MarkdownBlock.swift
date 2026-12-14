import Foundation

/// Parsed Markdown node types produced by MarkdownParser and rendered by the App.

public enum MarkdownAlignment: Equatable, Sendable {
  case leading, center, trailing
}

public enum MarkdownCallout: String, Equatable, Sendable {
  case note, tip, important, warning, caution

  public var title: String {
    switch self {
    case .note: "说明"
    case .tip: "提示"
    case .important: "重要"
    case .warning: "注意"
    case .caution: "警告"
    }
  }

  public var symbol: String {
    switch self {
    case .note: "info.circle.fill"
    case .tip: "lightbulb.fill"
    case .important: "exclamationmark.bubble.fill"
    case .warning: "exclamationmark.triangle.fill"
    case .caution: "xmark.octagon.fill"
    }
  }
}

public struct MarkdownListItem: Equatable, Sendable {
  public enum Marker: Equatable, Sendable {
    case bullet, number(Int), task(Bool)
    public var kind: Int {
      switch self {
      case .bullet: 0
      case .number: 1
      case .task: 2
      }
    }
  }

  public var depth: Int
  public var marker: Marker
  public var text: String

  public init(depth: Int, marker: Marker, text: String) {
    self.depth = depth
    self.marker = marker
    self.text = text
  }
}

public indirect enum MarkdownBlock: Equatable, Sendable {
  case paragraph(String)
  case heading(Int, String)
  case list([MarkdownListItem])
  case quote([MarkdownBlock])
  case callout(MarkdownCallout, String, [MarkdownBlock])
  case code(language: String, code: String)
  case table(header: [String], alignments: [MarkdownAlignment], rows: [[String]])
  case rule
}
