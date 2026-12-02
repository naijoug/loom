import SwiftUI

/// Preserve line and code boundaries while allowing native selection and standard web links.
struct AnswerText: View {
  let text: String
  var onSource: ((URL) -> Void)? = nil
  var body: some View {
    var code = false
    let lines = text.components(separatedBy: "\n").compactMap { line -> AttributedString? in
      if line.hasPrefix("```") {
        code.toggle()
        return nil
      }
      if code {
        var value = AttributedString(line)
        value.font = .system(.body, design: .monospaced)
        return value
      }
      let count = line.prefix(while: { $0 == "#" }).count
      let heading = (1...6).contains(count) && line.dropFirst(count).hasPrefix(" ")
      let content = heading ? String(line.dropFirst(count + 1)) : line
      var value =
        (try? AttributedString(
          markdown: content, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(content)
      if heading { value.font = .headline }
      return value
    }
    let value = lines.dropFirst().reduce(into: lines.first ?? AttributedString()) {
      $0.append(AttributedString("\n"))
      $0.append($1)
    }
    return Text(value).environment(
      \.openURL,
      OpenURLAction { url in
        if url.scheme == "loom-src", let onSource {
          onSource(url)
          return .handled
        }
        return ["http", "https"].contains(url.scheme?.lowercased() ?? "")
          ? .systemAction : .discarded
      })
  }
}
