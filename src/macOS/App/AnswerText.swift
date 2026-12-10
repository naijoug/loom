import SwiftUI

/// Renders model output. Markdown is parsed into blocks and each block kind has its
/// own component: headings, nested and task lists, quotes, GitHub-style callouts,
/// tables, rules and code (with light syntax colouring, diffs and shell blocks).
/// Inline Markdown keeps native selection; web links open in the browser and
/// `loom-src` links go to `onSource`.
struct AnswerText: View {
  let text: String
  var onSource: ((URL) -> Void)? = nil

  var body: some View {
    MarkdownBlocks(blocks: Markdown.parse(text))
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
}

// MARK: - Model

enum Markdown {
  indirect enum Block {
    case paragraph(String)
    case heading(Int, String)
    case list([ListItem])
    case quote([Block])
    case callout(Callout, String, [Block])
    case code(language: String, code: String)
    case table(header: [String], alignments: [HorizontalAlignment], rows: [[String]])
    case rule
  }

  struct ListItem {
    enum Marker {
      case bullet, number(Int), task(Bool)
      var kind: Int {
        switch self {
        case .bullet: 0
        case .number: 1
        case .task: 2
        }
      }
    }
    var depth: Int
    var marker: Marker
    var text: String
  }

  enum Callout: String {
    case note, tip, important, warning, caution
    var title: String {
      switch self {
      case .note: "说明"
      case .tip: "提示"
      case .important: "重要"
      case .warning: "注意"
      case .caution: "警告"
      }
    }
    var symbol: String {
      switch self {
      case .note: "info.circle.fill"
      case .tip: "lightbulb.fill"
      case .important: "exclamationmark.bubble.fill"
      case .warning: "exclamationmark.triangle.fill"
      case .caution: "xmark.octagon.fill"
      }
    }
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

  // MARK: Parsing

  static func parse(_ text: String) -> [Block] {
    let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\t", with: "    ")
      .components(separatedBy: "\n")
    var blocks = [Block]()
    var paragraph = [String]()
    var items = [ListItem]()
    var blankInList = false
    var i = 0

    func flushParagraph() {
      if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
      paragraph = []
    }
    func flushList() {
      if !items.isEmpty { blocks.append(.list(items)) }
      items = []
      blankInList = false
    }
    func flush() {
      flushParagraph()
      flushList()
    }

    while i < lines.count {
      let line = lines[i]
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      let indent = line.prefix(while: { $0 == " " }).count

      // Fenced code (``` or ~~~); an unclosed fence runs to the end while streaming.
      if let fence = fence(trimmed) {
        flush()
        let language = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
        var code = [String]()
        i += 1
        while i < lines.count {
          let candidate = lines[i].trimmingCharacters(in: .whitespaces)
          if candidate.hasPrefix(fence) && candidate.allSatisfy({ $0 == fence.first }) { break }
          let own = lines[i].prefix(while: { $0 == " " }).count
          code.append(String(lines[i].dropFirst(min(indent, own))))
          i += 1
        }
        blocks.append(.code(language: language.lowercased(), code: code.joined(separator: "\n")))
        i += 1
        continue
      }

      if trimmed.isEmpty {
        flushParagraph()
        if !items.isEmpty { blankInList = true }
        i += 1
        continue
      }

      // List items and their continuation lines.
      if let item = listItem(line) {
        flushParagraph()
        // A blank line followed by a different kind of top-level item starts a new list.
        if blankInList, let last = items.last, item.depth == 0, last.marker.kind != item.marker.kind {
          flushList()
        }
        items.append(item)
        blankInList = false
        i += 1
        continue
      }
      if !items.isEmpty {
        if indent >= 2 || !blankInList {
          items[items.count - 1].text += (blankInList ? "\n" : " ") + trimmed
          blankInList = false
          i += 1
          continue
        }
        flushList()
      }

      // Headings.
      let hashes = trimmed.prefix(while: { $0 == "#" }).count
      if (1...6).contains(hashes)
        && (trimmed.count == hashes || trimmed.dropFirst(hashes).hasPrefix(" "))
      {
        flush()
        let title = trimmed.dropFirst(hashes).trimmingCharacters(in: CharacterSet(charactersIn: " #"))
        blocks.append(.heading(hashes, title))
        i += 1
        continue
      }

      // Horizontal rule.
      if isRule(trimmed) {
        flush()
        blocks.append(.rule)
        i += 1
        continue
      }

      // Quotes and callouts.
      if trimmed.hasPrefix(">") {
        flush()
        var inner = [String]()
        while i < lines.count {
          let q = lines[i].trimmingCharacters(in: .whitespaces)
          guard q.hasPrefix(">") else { break }
          var rest = q.dropFirst()
          if rest.hasPrefix(" ") { rest = rest.dropFirst() }
          inner.append(String(rest))
          i += 1
        }
        if let first = inner.first, let (kind, title) = callout(first) {
          blocks.append(.callout(kind, title, parse(inner.dropFirst().joined(separator: "\n"))))
        } else {
          blocks.append(.quote(parse(inner.joined(separator: "\n"))))
        }
        continue
      }

      // Tables: a pipe row followed by a separator row.
      if trimmed.contains("|"), i + 1 < lines.count,
        let alignments = separator(lines[i + 1].trimmingCharacters(in: .whitespaces))
      {
        let header = cells(trimmed)
        flush()
        var rows = [[String]]()
        i += 2
        while i < lines.count {
          let row = lines[i].trimmingCharacters(in: .whitespaces)
          guard !row.isEmpty, row.contains("|") else { break }
          var values = cells(row)
          if values.count < header.count {
            values += Array(repeating: "", count: header.count - values.count)
          }
          rows.append(Array(values.prefix(header.count)))
          i += 1
        }
        let fitted = (0..<header.count).map { $0 < alignments.count ? alignments[$0] : .leading }
        blocks.append(.table(header: header, alignments: fitted, rows: rows))
        continue
      }

      paragraph.append(trimmed)
      i += 1
    }
    flush()
    return blocks
  }

  private static func fence(_ trimmed: String) -> String? {
    for marker in ["```", "~~~"] where trimmed.hasPrefix(marker) {
      return String(trimmed.prefix(while: { $0 == marker.first }))
    }
    return nil
  }

  private static func listItem(_ line: String) -> ListItem? {
    let indent = line.prefix(while: { $0 == " " }).count
    let rest = line.dropFirst(indent)
    var marker: ListItem.Marker
    var body: Substring
    if let first = rest.first, "-*+".contains(first), rest.dropFirst().hasPrefix(" ") {
      if isRule(String(rest)) { return nil }
      marker = .bullet
      body = rest.dropFirst(2)
    } else {
      let digits = rest.prefix(while: \.isNumber)
      guard !digits.isEmpty, digits.count <= 9 else { return nil }
      let after = rest.dropFirst(digits.count)
      guard let dot = after.first, ".)".contains(dot), after.dropFirst().hasPrefix(" ") else {
        return nil
      }
      marker = .number(Int(digits) ?? 1)
      body = after.dropFirst(2)
    }
    body = body.drop(while: { $0 == " " })
    if case .bullet = marker {
      let lower = body.lowercased()
      if lower.hasPrefix("[ ] ") || lower == "[ ]" {
        marker = .task(false)
        body = body.dropFirst(3).drop(while: { $0 == " " })
      } else if lower.hasPrefix("[x] ") || lower == "[x]" {
        marker = .task(true)
        body = body.dropFirst(3).drop(while: { $0 == " " })
      }
    }
    return ListItem(depth: indent / 2, marker: marker, text: String(body))
  }

  private static func isRule(_ trimmed: String) -> Bool {
    let compact = trimmed.replacingOccurrences(of: " ", with: "")
    guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else { return false }
    return compact.allSatisfy { $0 == first }
  }

  private static func callout(_ line: String) -> (Callout, String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.hasPrefix("[!"), let close = trimmed.firstIndex(of: "]") else { return nil }
    let name = trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2)..<close].lowercased()
    guard let kind = Callout(rawValue: name) else { return nil }
    let title = trimmed[trimmed.index(after: close)...].trimmingCharacters(in: .whitespaces)
    return (kind, title.isEmpty ? kind.title : title)
  }

  private static func separator(_ line: String) -> [HorizontalAlignment]? {
    guard line.contains("-") else { return nil }
    let parts = cells(line)
    guard !parts.isEmpty else { return nil }
    var result = [HorizontalAlignment]()
    for part in parts {
      let p = part.replacingOccurrences(of: " ", with: "")
      guard !p.isEmpty, p.allSatisfy({ $0 == "-" || $0 == ":" }), p.contains("-") else { return nil }
      let left = p.hasPrefix(":")
      let right = p.hasSuffix(":")
      result.append(left && right ? .center : right ? .trailing : .leading)
    }
    return result
  }

  private static func cells(_ line: String) -> [String] {
    var row = line.trimmingCharacters(in: .whitespaces)
    if row.hasPrefix("|") { row.removeFirst() }
    if row.hasSuffix("|") && !row.hasSuffix("\\|") { row.removeLast() }
    var cells = [String]()
    var current = ""
    var escaped = false
    var inCode = false
    for ch in row {
      if escaped {
        current.append(ch)
        escaped = false
      } else if ch == "\\" {
        escaped = true
      } else if ch == "`" {
        inCode.toggle()
        current.append(ch)
      } else if ch == "|" && !inCode {
        cells.append(current.trimmingCharacters(in: .whitespaces))
        current = ""
      } else {
        current.append(ch)
      }
    }
    cells.append(current.trimmingCharacters(in: .whitespaces))
    return cells
  }

  // MARK: Inline

  /// Inline Markdown with styled code spans and links.
  static func inline(_ value: String) -> AttributedString {
    var text =
      (try? AttributedString(
        markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
      ?? AttributedString(value)
    for run in text.runs {
      if let intent = run.inlinePresentationIntent, intent.contains(.code) {
        text[run.range].font = .system(size: 12.5, design: .monospaced)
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

// MARK: - Views

private struct MarkdownBlocks: View {
  let blocks: [Markdown.Block]
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
        BlockView(block: block, first: index == 0)
      }
    }
  }
}

private struct BlockView: View {
  let block: Markdown.Block
  let first: Bool
  var body: some View {
    switch block {
    case .paragraph(let value):
      Text(Markdown.inline(value))
        .font(Typo.body)
        .lineSpacing(4)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    case .heading(let level, let value):
      HeadingView(level: level, text: value, first: first)
    case .list(let items):
      ListBlock(items: items)
    case .quote(let inner):
      MarkdownBlocks(blocks: inner)
        .foregroundStyle(Palette.text2)
        .padding(.leading, 14)
        .padding(.vertical, 2)
        .overlay(alignment: .leading) {
          RoundedRectangle(cornerRadius: 1.5).fill(Palette.lineStrong).frame(width: 3)
        }
    case .callout(let kind, let title, let inner):
      CalloutView(kind: kind, title: title, blocks: inner)
    case .code(let language, let code):
      CodeBlock(language: language, code: code)
    case .table(let header, let alignments, let rows):
      TableBlock(header: header, alignments: alignments, rows: rows)
    case .rule:
      Rectangle().fill(Palette.line).frame(height: 1).padding(.vertical, 6)
    }
  }
}

private struct HeadingView: View {
  let level: Int
  let text: String
  let first: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(Markdown.inline(text))
        .font(font)
        .foregroundStyle(level >= 4 ? Palette.text2 : Palette.text)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
      if level == 1 { Rectangle().fill(Palette.line).frame(height: 1) }
    }
    .padding(.top, first ? 0 : level <= 2 ? 10 : 4)
  }
  private var font: Font {
    switch level {
    case 1: .system(size: 21, weight: .bold)
    case 2: .system(size: 17, weight: .semibold)
    case 3: .system(size: 15, weight: .semibold)
    default: .system(size: 14, weight: .semibold)
    }
  }
}

private struct ListBlock: View {
  let items: [Markdown.ListItem]
  var body: some View {
    let numbers = Self.numbers(items)
    let base = items.map(\.depth).min() ?? 0
    VStack(alignment: .leading, spacing: 7) {
      ForEach(Array(items.enumerated()), id: \.offset) { index, item in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          marker(item, number: numbers[index])
          Text(Markdown.inline(item.text))
            .font(Typo.body)
            .foregroundStyle(isDone(item) ? Palette.text3 : Palette.text)
            .strikethrough(isDone(item), color: Palette.text3)
            .lineSpacing(4)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, CGFloat(min(item.depth - base, 6)) * 22)
      }
    }
  }

  @ViewBuilder private func marker(_ item: Markdown.ListItem, number: Int) -> some View {
    switch item.marker {
    case .bullet:
      Text(["•", "◦", "▪︎"][item.depth % 3])
        .font(Typo.body.weight(.bold))
        .foregroundStyle(Palette.accent.opacity(0.8))
        .frame(width: 16, alignment: .center)
    case .number:
      Text("\(number).")
        .font(Typo.body.monospacedDigit().weight(.medium))
        .foregroundStyle(Palette.text2)
        .frame(minWidth: 20, alignment: .trailing)
    case .task(let done):
      Image(systemName: done ? "checkmark.square.fill" : "square")
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(done ? Palette.success : Palette.text3)
        .frame(width: 16)
    }
  }

  private func isDone(_ item: Markdown.ListItem) -> Bool {
    if case .task(true) = item.marker { return true }
    return false
  }

  /// Sequential numbers per nesting level; models often write "1." for every item.
  static func numbers(_ items: [Markdown.ListItem]) -> [Int] {
    var counters = [Int: Int]()
    return items.map { item in
      counters = counters.filter { $0.key <= item.depth }
      guard case .number(let n) = item.marker else {
        counters[item.depth] = nil
        return 0
      }
      let next = counters[item.depth].map { $0 + 1 } ?? n
      counters[item.depth] = next
      return next
    }
  }
}

private struct CalloutView: View {
  let kind: Markdown.Callout
  let title: String
  let blocks: [Markdown.Block]
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 7) {
        Image(systemName: kind.symbol).font(.system(size: 12.5, weight: .semibold))
        Text(title).font(Typo.uiMedium)
      }
      .foregroundStyle(kind.tint)
      if !blocks.isEmpty { MarkdownBlocks(blocks: blocks) }
    }
    .padding(.leading, 16)
    .padding(.trailing, 14)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(kind.tint.opacity(0.07))
    .overlay(alignment: .leading) { Rectangle().fill(kind.tint).frame(width: 3) }
    .clipShape(RoundedRectangle(cornerRadius: Theme.corner + 2))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner + 2).strokeBorder(kind.tint.opacity(0.22), lineWidth: 1)
    )
  }
}

private struct TableBlock: View {
  let header: [String]
  let alignments: [HorizontalAlignment]
  let rows: [[String]]
  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
        GridRow {
          ForEach(header.indices, id: \.self) { c in
            cell(header[c], column: c, header: true, stripe: false)
          }
        }
        ForEach(rows.indices, id: \.self) { r in
          Rectangle().fill(Palette.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
          GridRow {
            ForEach(header.indices, id: \.self) { c in
              cell(rows[r][c], column: c, header: false, stripe: r % 2 == 1)
            }
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: Theme.corner + 2))
      .overlay(RoundedRectangle(cornerRadius: Theme.corner + 2).strokeBorder(Palette.line, lineWidth: 1))
      .padding(1)
    }
  }

  private func cell(_ value: String, column: Int, header: Bool, stripe: Bool) -> some View {
    let alignment = Alignment(horizontal: alignments[column], vertical: .center)
    return Text(Markdown.inline(value))
      .font(header ? Typo.uiMedium : Typo.ui)
      .lineSpacing(2)
      .textSelection(.enabled)
      .frame(minWidth: 48, maxWidth: 320, alignment: alignment)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 12)
      .padding(.vertical, header ? 8 : 7)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
      .background(header ? Palette.hover : stripe ? Palette.hover.opacity(0.45) : Palette.surface)
  }
}

// MARK: - Code

private struct CodeBlock: View {
  let language: String
  let code: String
  @State private var copied = false
  @State private var width: CGFloat = 0
  @Environment(\.colorScheme) private var colorScheme

  private var kind: Kind { Kind(language) }
  private var lines: [String] { code.components(separatedBy: "\n") }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 7) {
        Image(systemName: kind.symbol).font(.system(size: 10, weight: .semibold))
        Text(kind.title(language)).font(Typo.caption.weight(.medium))
        if lines.count > 1 {
          Text("\(lines.count) 行").font(Typo.caption).foregroundStyle(Palette.text3)
        }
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
        }
        .buttonStyle(.loom(.ghost, small: true))
      }
      .foregroundStyle(Palette.text2)
      .padding(.leading, 12)
      .padding(.trailing, 6)
      .frame(height: 32)
      .background(Palette.hover.opacity(0.6))
      .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
      ScrollView(.horizontal) {
        if kind == .diff {
          diffBody
        } else {
          HStack(alignment: .top, spacing: 0) {
            if let gutter {
              Text(gutter)
                .font(Typo.mono)
                .lineSpacing(3)
                .foregroundStyle(Palette.text3.opacity(0.8))
                .multilineTextAlignment(.trailing)
                .padding(.trailing, 12)
                .fixedSize()
            }
            Text(Highlighter.highlight(code, kind: kind))
              .font(Typo.mono)
              .lineSpacing(3)
              .textSelection(.enabled)
              .fixedSize()
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 12)
        }
      }
      .background {
        GeometryReader { proxy in
          SwiftUI.Color.clear
            .onAppear { width = proxy.size.width }
            .onChange(of: proxy.size.width) { _, value in width = value }
        }
      }
    }
    .background(Palette.sunken)
    .clipShape(RoundedRectangle(cornerRadius: Theme.corner + 2))
    .overlay(RoundedRectangle(cornerRadius: Theme.corner + 2).strokeBorder(Palette.line, lineWidth: 1))
    .environment(\.colorScheme, kind == .shell ? .dark : colorScheme)
  }

  /// Line numbers for longer code; shell blocks get a prompt for each command line.
  private var gutter: String? {
    if kind == .shell {
      let prompts = lines.map { line -> String in
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.isEmpty || t.hasPrefix("#") ? " " : "$"
      }
      return prompts.contains("$") && lines.count <= 40 ? prompts.joined(separator: "\n") : nil
    }
    guard lines.count > 3 else { return nil }
    return (1...lines.count).map(String.init).joined(separator: "\n")
  }

  private var diffBody: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
        let style = DiffLine(line)
        Text(line.isEmpty ? " " : line)
          .font(Typo.mono)
          .fontWeight(style == .header ? .semibold : .regular)
          .foregroundStyle(style.foreground)
          .textSelection(.enabled)
          .fixedSize()
          .padding(.horizontal, 14)
          .padding(.vertical, 1.5)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(style.background)
      }
    }
    .padding(.vertical, 8)
    .frame(minWidth: width, alignment: .leading)
  }

  enum Kind: Equatable {
    case plain, shell, diff, hash, dashComment, cLike, json
    init(_ language: String) {
      switch language {
      case "", "text", "plain", "plaintext", "txt", "markdown", "md", "output", "log":
        self = .plain
      case "sh", "bash", "zsh", "shell", "console", "terminal", "fish", "ps", "powershell":
        self = .shell
      case "diff", "patch": self = .diff
      case "py", "python", "rb", "ruby", "yaml", "yml", "toml", "r", "perl", "dockerfile", "makefile", "ini",
        "conf", "nix", "elixir", "ex":
        self = .hash
      case "sql", "lua", "haskell", "hs": self = .dashComment
      case "json", "jsonc", "json5": self = .json
      default: self = .cLike
      }
    }
    var symbol: String {
      switch self {
      case .shell: "terminal"
      case .diff: "plusminus"
      case .plain: "text.alignleft"
      default: "chevron.left.forwardslash.chevron.right"
      }
    }
    func title(_ language: String) -> String {
      let names = [
        "swift": "Swift", "ts": "TypeScript", "typescript": "TypeScript", "tsx": "TSX", "js": "JavaScript",
        "javascript": "JavaScript", "jsx": "JSX", "py": "Python", "python": "Python", "rs": "Rust",
        "rust": "Rust", "go": "Go", "rb": "Ruby", "ruby": "Ruby", "java": "Java", "kt": "Kotlin",
        "kotlin": "Kotlin", "c": "C", "cpp": "C++", "c++": "C++", "cs": "C#", "csharp": "C#", "json": "JSON",
        "yaml": "YAML", "yml": "YAML", "toml": "TOML", "sql": "SQL", "html": "HTML", "css": "CSS",
        "sh": "Shell", "bash": "Bash", "zsh": "Zsh", "shell": "Shell", "console": "终端", "diff": "Diff",
        "patch": "Patch", "md": "Markdown", "markdown": "Markdown",
      ]
      if language.isEmpty { return self == .plain ? "文本" : "代码" }
      return names[language] ?? language
    }
  }

  enum DiffLine: Equatable {
    case added, removed, hunk, header, context
    init(_ line: String) {
      if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("diff ")
        || line.hasPrefix("index ")
      {
        self = .header
      } else if line.hasPrefix("@@") {
        self = .hunk
      } else if line.hasPrefix("+") {
        self = .added
      } else if line.hasPrefix("-") {
        self = .removed
      } else {
        self = .context
      }
    }
    var foreground: Color {
      switch self {
      case .added: Palette.success
      case .removed: Palette.danger
      case .hunk: Palette.accent
      case .header: Palette.text2
      case .context: Palette.text
      }
    }
    var background: Color {
      switch self {
      case .added: Palette.success.opacity(0.1)
      case .removed: Palette.danger.opacity(0.1)
      case .hunk: Palette.accent.opacity(0.07)
      default: .clear
      }
    }
  }
}

/// Small regex tokenizer: comments, strings, numbers, keywords and type names.
/// It favours being quick and predictable over being exact for every language.
private enum Highlighter {
  static func highlight(_ code: String, kind: CodeBlock.Kind) -> AttributedString {
    var result = AttributedString(code)
    result.foregroundColor = Palette.text
    guard kind != .plain, kind != .diff, code.utf16.count < 40_000 else { return result }
    let comment: String
    switch kind {
    case .hash, .shell: comment = #"#[^\n]*"#
    case .dashComment: comment = #"--[^\n]*"#
    case .json: comment = #"//[^\n]*"#
    default: comment = #"//[^\n]*|/\*[\s\S]*?\*/"#
    }
    let string = #""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`"#
    let number = #"\b(?:0x[0-9a-fA-F_]+|\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?)\b"#
    let pattern =
      "(?<comment>\(comment))|(?<string>\(string))|(?<number>\(number))|(?<word>[A-Za-z_][A-Za-z0-9_]*)"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
    let ns = code as NSString
    let lowercaseKeywords = kind == .dashComment
    for match in regex.matches(in: code, range: NSRange(location: 0, length: ns.length)) {
      var color: Color?
      var italic = false
      if match.range(withName: "comment").location != NSNotFound {
        color = Palette.text3
        italic = true
      } else if match.range(withName: "string").location != NSNotFound {
        color = Syntax.string
      } else if match.range(withName: "number").location != NSNotFound {
        color = Syntax.number
      } else if match.range(withName: "word").location != NSNotFound {
        let word = ns.substring(with: match.range)
        if keywords.contains(lowercaseKeywords ? word.lowercased() : word) {
          color = Syntax.keyword
        } else if kind != .shell, kind != .json, word.count > 1, word.first?.isUppercase == true {
          color = Syntax.type
        }
      }
      guard let color, let range = Range(match.range, in: code),
        let lower = AttributedString.Index(range.lowerBound, within: result),
        let upper = AttributedString.Index(range.upperBound, within: result)
      else { continue }
      result[lower..<upper].foregroundColor = color
      if italic { result[lower..<upper].font = Font.system(size: 12.5, design: .monospaced).italic() }
    }
    return result
  }

  static let keywords: Set<String> = [
    "let", "var", "const", "func", "function", "fn", "def", "class", "struct", "enum", "protocol",
    "interface", "impl", "trait", "extension", "import", "from", "export", "return", "if", "else", "elif",
    "for", "while", "do", "in", "of", "switch", "case", "default", "break", "continue", "guard", "defer",
    "try", "catch", "throw", "throws", "async", "await", "yield", "static", "public", "private", "internal",
    "fileprivate", "open", "final", "override", "mut", "pub", "use", "mod", "crate", "self", "Self", "super",
    "this", "new", "typeof", "instanceof", "void", "null", "nil", "None", "True", "False", "true", "false",
    "and", "or", "not", "is", "as", "lambda", "with", "pass", "raise", "except", "finally", "package", "type",
    "where", "match", "when", "val", "object", "data", "sealed", "abstract", "extends", "implements",
    "namespace", "using", "go", "chan", "select", "insert", "update", "delete", "join", "on", "group", "by",
    "order", "having", "create", "table", "alter", "drop", "into", "values", "set", "begin", "end", "then",
    "local", "echo", "fi", "esac", "done", "readonly", "some", "any", "init", "deinit", "inout", "required",
    "convenience", "lazy", "weak", "unowned", "actor", "nonisolated", "macro", "repeat", "loop", "unsafe",
    "limit", "exists", "union", "all", "distinct", "sudo", "cd", "source",
  ]
}

private enum Syntax {
  static let keyword = dynamic(light: (0.55, 0.22, 0.78), dark: (0.80, 0.56, 0.98))
  static let string = dynamic(light: (0.14, 0.52, 0.30), dark: (0.55, 0.82, 0.55))
  static let number = dynamic(light: (0.72, 0.42, 0.08), dark: (0.96, 0.70, 0.42))
  static let type = dynamic(light: (0.10, 0.45, 0.62), dark: (0.45, 0.78, 0.92))
  static let inlineCode = dynamic(light: (0.72, 0.20, 0.33), dark: (0.95, 0.62, 0.68))
  static let inlineCodeBackground = Color(
    nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.05)
    })
  private static func dynamic(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let c = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        return NSColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
      })
  }
}
