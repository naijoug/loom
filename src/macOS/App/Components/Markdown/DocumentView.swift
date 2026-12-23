import LoomCore
import SwiftUI

/// A whole Markdown document that scrolls: links to a section move to it, links to another file
/// go to `follow`.
struct DocumentView: View {
  let text: String
  let follow: (URL) -> Void
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        AnswerText(
          text: text, anchor: "document",
          onLink: { url in
            guard url.path().isEmpty else { return follow(url) }
            let slug = url.fragment()?.removingPercentEncoding
            guard let heading = MarkdownOutline.headings(Markdown.parse(text)).first(where: { $0.slug == slug })
            else { return }
            withAnimation(.snappy(duration: 0.25)) {
              proxy.scrollTo(AnswerText.headingID("document", heading.id), anchor: .top)
            }
          }
        )
        .padding(24)
        .frame(maxWidth: 820, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
}
