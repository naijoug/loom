import LoomCore
import SwiftUI

/// Fenced code block with language label, copy button and syntax colors.

struct CodeBlock: View {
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

  enum Kind: Hashable {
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
