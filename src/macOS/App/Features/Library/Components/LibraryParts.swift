import LoomCore
import SwiftUI

/// Small pieces shared by the library's lists, details and table: status marks, tags, findings
/// and source links.

extension ResearchLibrary.Status {
  var title: String {
    switch self {
    case .yes: "具备"
    case .partial: "部分具备"
    case .no: "没有"
    case .unknown: "未见说明"
    }
  }
  var symbol: String {
    switch self {
    case .yes: "checkmark.circle.fill"
    case .partial: "circle.lefthalf.filled"
    case .no: "minus.circle"
    case .unknown: "circle.dotted"
    }
  }
  @MainActor var tint: Color {
    switch self {
    case .yes: Palette.success
    case .partial: Palette.warning
    case .no, .unknown: Palette.text3
    }
  }
}

struct StatusMark: View {
  let status: ResearchLibrary.Status
  var size: CGFloat = 13
  var body: some View {
    Image(systemName: status.symbol)
      .font(.system(size: size, weight: .medium))
      .foregroundStyle(status.tint)
      .opacity(status == .unknown ? 0.5 : 1)
      .accessibilityLabel(status.title)
  }
}

/// How a product does a feature. Notes keep one mechanism per line, its name in bold.
struct FindingText: View {
  let finding: ResearchLibrary.Finding?
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let how = finding?.how, !how.isEmpty {
        ForEach(Array(how.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
          Text(Markdown.inline(line)).font(Typo.ui).lineSpacing(3)
            .foregroundStyle(Palette.text)
            .fixedSize(horizontal: false, vertical: true)
        }
      } else if finding?.status.present == true {
        Text("调研没有写明做法。").font(Typo.ui).foregroundStyle(Palette.text3)
      }
      SourceLinks(sources: finding?.sources ?? [])
    }
    .textSelection(.enabled)
  }
}

/// Where a finding was read; web pages only, so nothing in a library can open anything else.
struct SourceLinks: View {
  let sources: [String]
  var body: some View {
    let links = sources.compactMap(URL.init(string:)).filter { ["http", "https"].contains($0.scheme?.lowercased()) }
    if !links.isEmpty {
      FlowLayout(spacing: 10) {
        ForEach(Array(links.enumerated()), id: \.offset) { _, url in
          Link(destination: url) {
            HStack(spacing: 3) {
              Text(Self.name(url)).lineLimit(1).truncationMode(.middle)
              Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold))
            }
            .font(Typo.caption).foregroundStyle(Palette.accent)
          }
          .help(url.absoluteString)
        }
      }
    }
  }
  /// The file for a repository link, otherwise the site.
  static func name(_ url: URL) -> String {
    if url.host() == "github.com", url.pathComponents.count > 5 { return url.lastPathComponent }
    return (url.host() ?? url.absoluteString).replacingOccurrences(of: "www.", with: "")
  }
}

struct TagRow: View {
  let tags: [String]
  var body: some View {
    if !tags.isEmpty {
      FlowLayout(spacing: 5) { ForEach(tags, id: \.self) { MetaChip(text: $0) } }
    }
  }
}

/// Shown where a filter leaves nothing.
struct NoMatches: View {
  let text: String
  var body: some View {
    Text(text).font(Typo.ui).foregroundStyle(Palette.text3)
      .frame(maxWidth: .infinity).padding(.vertical, 40)
  }
}
