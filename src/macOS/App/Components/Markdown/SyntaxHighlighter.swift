import LoomCore
import SwiftUI

/// Lightweight keyword/string/comment highlighter used by code blocks.

/// Small regex tokenizer: comments, strings, numbers, keywords and type names.
/// It favours being quick and predictable over being exact for every language.
enum Highlighter {
  private struct CacheKey: Hashable {
    let code: String
    let kind: CodeBlock.Kind
  }

  private static let cache = BoundedCache<CacheKey, AttributedString>(
    maxEntries: 128, maxCost: 2_097_152)

  static func highlight(_ code: String, kind: CodeBlock.Kind) -> AttributedString {
    cache.getOrInsert(CacheKey(code: code, kind: kind), cost: max(1, code.utf8.count)) {
      highlightUncached(code, kind: kind)
    }
  }

  private static func highlightUncached(_ code: String, kind: CodeBlock.Kind) -> AttributedString {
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

enum Syntax {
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
