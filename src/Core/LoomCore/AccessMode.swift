import Foundation

/// Who decides when an agent wants to do something that needs approval.
/// `read` is internal (Research, diagnostics); Chat offers ask, auto and full.
public enum AccessMode: String, Codable, CaseIterable, Sendable {
  case read, ask, auto, full

  public static let chat: [AccessMode] = [.ask, .auto, .full]

  public var writable: Bool { self != .read }

  /// Value bound into native session identities. `read` and `ask` keep the
  /// values used before modes existed so earlier sessions still resume natively.
  var binding: String {
    switch self {
    case .read: "read"
    case .ask: "write"
    case .auto: "auto"
    case .full: "full"
    }
  }

  /// Resolve the wire fields: `access` wins, otherwise the legacy `write` flag.
  public init(access: String?, write: Bool) {
    self = access.flatMap(AccessMode.init(rawValue:)) ?? (write ? .ask : .read)
  }

  public var label: String {
    switch self {
    case .read: "read-only"
    case .ask: "workspace write · ask"
    case .auto: "workspace write · auto review"
    case .full: "full access"
    }
  }
}

extension Agent {
  /// Modes the agent can honour. Agents without an automatic reviewer skip `auto`.
  public func supports(_ mode: AccessMode) -> Bool {
    switch mode {
    case .read: return !isCustomACP
    case .ask, .full: return true
    case .auto: return self == .codex || self == .claude
    }
  }
}
