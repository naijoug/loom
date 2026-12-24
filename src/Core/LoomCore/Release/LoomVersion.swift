import Foundation

/// The one version shared by Loom.app, loomd and the loom CLI. `scripts/set-version.sh`
/// keeps this file, `VERSION` and `src/macOS/project.yml` in step; a unit test checks them.
public struct LoomVersion: Comparable, Sendable, CustomStringConvertible {
  public let marketing: String
  /// When the version was set, as YYMMDDHHmm in local time (releases up to 0.1.3 counted 1–4).
  public let build: Int

  public static let current = LoomVersion(marketing: "0.1.3", build: 2612232042)

  public init(marketing: String, build: Int) {
    self.marketing = marketing
    self.build = build
  }

  /// Parses the `version` and `build` fields loomd reports; nil for an older loomd without them.
  public init?(fields: [String: String]) {
    guard let marketing = fields["version"], !marketing.isEmpty,
      let build = fields["build"].flatMap(Int.init)
    else { return nil }
    self.init(marketing: marketing, build: build)
  }

  public var description: String { "\(marketing) (\(build))" }
  var fields: [String: String] { ["version": marketing, "build": String(build)] }

  /// Numeric parts of the marketing version; a pre-release suffix such as "-rc1" is ignored.
  private var parts: [Int] {
    marketing.split(separator: "-").first.map {
      $0.split(separator: ".").map { Int($0) ?? 0 }
    } ?? []
  }

  public static func < (a: LoomVersion, b: LoomVersion) -> Bool {
    let x = a.parts, y = b.parts
    for i in 0..<max(x.count, y.count) {
      let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
      if l != r { return l < r }
    }
    return a.build < b.build
  }
  public static func == (a: LoomVersion, b: LoomVersion) -> Bool { !(a < b) && !(b < a) }
}
