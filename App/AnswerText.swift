import SwiftUI

/// Lightweight Markdown rendering: paragraphs, headings, lists, quotes and fenced code
/// blocks. Inline Markdown keeps native selection and standard web links.
struct AnswerText: View {
  let text: String
  var onSource: ((URL) -> Void)? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array(Self.blocks(text).enumerated()), id: \.offset) { _, block in
        switch block {
        case .paragraph(let value):
          Text(Self.inline(value))
            .lineSpacing(3)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        case .heading(let level, let value):
          Text(Self.inline(value))
            .font(level <= 1 ? .title3.bold() : level == 2 ? .headline : .subheadline.bold())
            .padding(.top, 4)
            .textSelection(.enabled)
        case .quote(let value):
          Text(Self.inline(value))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
            .padding(.leading, 10)
            .overlay(alignment: .leading) {
              RoundedRectangle(cornerRadius: 1).fill(Color.secondary.opacity(0.4)).frame(width: 3)
            }
        case .code(let language, let value):
          CodeBlock(language: language, code: value)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .environment(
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

  enum Block {
    case paragraph(String)
    case heading(Int, String)
    case quote(String)
    case code(String, String)
  }

  static func blocks(_ text: String) -> [Block] {
    var blocks = [Block]()
    var paragraph = [String]()
    var quote = [String]()
    var code: (language: String, lines: [String])?
    func flush() {
      if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
      if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))) }
      paragraph = []
      quote = []
    }
    for line in text.components(separatedBy: "\n") {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("```") {
        if let open = code {
          blocks.append(.code(open.language, open.lines.joined(separator: "\n")))
          code = nil
        } else {
          flush()
          code = (String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces), [])
        }
        continue
      }
      if code != nil {
        code?.lines.append(line)
        continue
      }
      if trimmed.isEmpty {
        flush()
        continue
      }
      let hashes = line.prefix(while: { $0 == "#" }).count
      if (1...6).contains(hashes) && line.dropFirst(hashes).hasPrefix(" ") {
        flush()
        blocks.append(.heading(hashes, String(line.dropFirst(hashes + 1))))
        continue
      }
      if trimmed.hasPrefix("> ") || trimmed == ">" {
        if !paragraph.isEmpty { flush() }
        quote.append(String(trimmed.dropFirst(trimmed == ">" ? 1 : 2)))
        continue
      }
      if !quote.isEmpty { flush() }
      paragraph.append(bullet(line))
    }
    if let open = code { blocks.append(.code(open.language, open.lines.joined(separator: "\n"))) }
    flush()
    return blocks
  }

  /// Render "- item" and "* item" as typographic bullets, keeping indentation.
  private static func bullet(_ line: String) -> String {
    let indent = line.prefix(while: { $0 == " " })
    let rest = line.dropFirst(indent.count)
    guard rest.hasPrefix("- ") || rest.hasPrefix("* ") else { return line }
    return indent + "•  " + rest.dropFirst(2)
  }

  static func inline(_ value: String) -> AttributedString {
    (try? AttributedString(
      markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
      ?? AttributedString(value)
  }
}

private struct CodeBlock: View {
  let language: String
  let code: String
  @State private var copied = false
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(language.isEmpty ? "code" : language)
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
        Spacer()
        Button {
          copyToPasteboard(code)
          copied = true
          Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
          }
        } label: {
          Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
            .font(.caption)
        }
        .buttonStyle(.borderless)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(Theme.fill)
      ScrollView(.horizontal) {
        Text(code)
          .font(.system(.callout, design: .monospaced))
          .lineSpacing(2)
          .textSelection(.enabled)
          .fixedSize()
          .padding(12)
      }
    }
    .background(Color(nsColor: .textBackgroundColor).opacity(0.6))
    .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.hairline, lineWidth: 1))
  }
}
