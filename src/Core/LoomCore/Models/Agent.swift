import Darwin
import Foundation
import LoomSystem

/// Identity of a coding agent: the installed CLIs (Codex, Claude, OpenCode), a registered ACP agent,
/// or Loom's own harness (`loom`), which calls model providers directly.

public enum Agent: RawRepresentable, Codable, Hashable, Sendable {
  case codex, claude, opencode
  /// Loom Agent: Loom's own agent loop over an API provider (see Agents/LoomAgent).
  case loom
  case acp(String)
  @available(*, deprecated, renamed: "builtIns")
  public static var allCases: [Agent] { builtIns }
  public static let builtIns: [Agent] = [.codex, .claude, .opencode]
  public init?(rawValue: String) {
    switch rawValue {
    case "codex": self = .codex
    case "claude": self = .claude
    case "opencode": self = .opencode
    case "loom": self = .loom
    default:
      guard
        rawValue.range(of: #"^acp\.[a-z0-9][a-z0-9-]{0,47}\z"#, options: .regularExpression) != nil
      else { return nil }
      self = .acp(String(rawValue.dropFirst(4)))
    }
  }
  public var rawValue: String {
    switch self {
    case .codex: return "codex"
    case .claude: return "claude"
    case .opencode: return "opencode"
    case .loom: return "loom"
    case .acp(let key): return "acp." + key
    }
  }
  public var isCustomACP: Bool {
    if case .acp = self { return true }
    return false
  }
}
