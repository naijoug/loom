import LoomCore
import SwiftUI

/// A research answer taken apart for display: the report's text, the library it carries, its
/// sections and the web pages it links. Parsed once per answer.
final class ReportContent {
  let text: String
  let library: ResearchLibrary?
  let headings: [MarkdownHeading]
  let links: [MarkdownWebLink]
  /// The answer carries a library block that is unfinished or cannot be read.
  let pendingLibrary: Bool

  private init(_ answer: String) {
    let found = ResearchLibrary.extract(answer)
    library = found?.library
    var text = found?.text ?? answer
    let cut = found == nil ? text.range(of: "```loom-library") : nil
    if let cut { text = String(text[..<cut.lowerBound]) }
    pendingLibrary = cut != nil
    self.text = text
    headings = MarkdownOutline.headings(Markdown.parse(text))
    links = MarkdownOutline.webLinks(text)
  }

  private static let cache = BoundedCache<String, ReportContent>(maxEntries: 32, maxCost: 8_388_608)
  static func of(_ answer: String) -> ReportContent {
    cache.getOrInsert(answer, cost: max(1, answer.utf8.count)) { ReportContent(answer) }
  }

  /// Sections worth listing: the two highest levels under the report's own title.
  var outline: [(heading: MarkdownHeading, depth: Int)] {
    var levels = Set(headings.map(\.level)).sorted()
    if let top = levels.first, headings.filter({ $0.level == top }).count == 1, levels.count > 1 { levels.removeFirst() }
    let shown = levels.prefix(2)
    return headings.compactMap { heading in
      shown.firstIndex(of: heading.level).map { (heading, $0) }
    }
  }
}
