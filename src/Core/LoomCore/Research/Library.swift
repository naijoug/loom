import Foundation

// A research library: the products of one topic, the features they were compared on, and how each
// product does each feature. One JSON file per topic (`*.library.json`) in a project, or a
// ```loom-library block in a Research answer.

public struct ResearchLibrary: Codable, Equatable, Sendable {
  public static let format = "loom-library/1"
  public static let fileSuffix = ".library.json"
  public static let fence = "loom-library"

  public enum Status: String, Codable, Sendable, CaseIterable {
    case yes, partial, no, unknown
    /// Whether the product has the feature at all.
    public var present: Bool { self == .yes || self == .partial }
  }
  public struct Group: Codable, Equatable, Identifiable, Sendable {
    public let id, title: String
  }
  public struct Feature: Codable, Equatable, Identifiable, Sendable {
    public let id, title: String
    public var group: String?
    public var summary: String?
  }
  /// One cell: whether a product has a feature, how it does it and where that was read.
  public struct Finding: Codable, Equatable, Sendable {
    public let status: Status
    public var how: String?
    public var sources: [String]?
  }
  public struct Product: Codable, Equatable, Identifiable, Sendable {
    public let id, name: String
    /// The product the research is for, so its gaps can be shown.
    public var own: Bool?
    public var url, note, summary: String?
    public var stars: Int?
    public var tags: [String]?
    public var features: [String: Finding]
    enum CodingKeys: String, CodingKey {
      case id, name, url, note, summary, stars, tags, features
      case own = "self"
    }
    public var isOwn: Bool { own == true }
    public func status(_ feature: String) -> Status { features[feature]?.status ?? .unknown }
    public var presentCount: Int { features.values.reduce(0) { $0 + ($1.status.present ? 1 : 0) } }
  }

  public let format, title: String
  public var summary, updated, report: String?
  public var groups: [Group]?
  public var features: [Feature]
  public var products: [Product]

  public var own: Product? { products.first(where: \.isOwn) }
  /// The products looked at, without the one the research is for.
  public var others: [Product] { products.filter { !$0.isOwn } }
  /// Products that have the feature, those that only partly do last.
  public func having(_ feature: String) -> [Product] {
    others.filter { $0.status(feature) == .yes } + others.filter { $0.status(feature) == .partial }
  }
  /// Tags by how many products carry them.
  public var tags: [String] {
    var count = [String: Int]()
    for tag in others.flatMap({ $0.tags ?? [] }) { count[tag, default: 0] += 1 }
    return count.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
  }
  /// Features by group in the file's order; those without a known group come last.
  public var sections: [(group: Group, features: [Feature])] {
    let known = groups ?? []
    let ids = Set(known.map(\.id))
    var result = known.map { group in (group, features.filter { $0.group == group.id }) }
    let rest = features.filter { !ids.contains($0.group ?? "") }
    if !rest.isEmpty { result.append((Group(id: "-", title: known.isEmpty ? "功能" : "其他"), rest)) }
    return result.filter { !$0.1.isEmpty }
  }

  /// Decodes and checks a library; the error says what to correct.
  public static func parse(_ data: Data) throws -> ResearchLibrary {
    let library: ResearchLibrary
    do {
      library = try JSONDecoder().decode(ResearchLibrary.self, from: data)
    } catch let error as DecodingError {
      throw LoomError("资料库格式有误：" + describe(error))
    }
    if let problem = library.problems.first { throw LoomError("资料库格式有误：" + problem) }
    return library
  }

  var problems: [String] {
    var found = [String]()
    if format != Self.format { found.append("format 应为 \(Self.format)") }
    if title.trimmingCharacters(in: .whitespaces).isEmpty { found.append("缺少 title") }
    if features.isEmpty { found.append("没有功能") }
    if products.isEmpty { found.append("没有产品") }
    let ids = Set(features.map(\.id))
    if ids.count != features.count { found.append("功能编号重复") }
    if Set(products.map(\.id)).count != products.count { found.append("产品编号重复") }
    if products.filter(\.isOwn).count > 1 { found.append("只能有一个 self 产品") }
    for product in products {
      for id in product.features.keys.sorted() where !ids.contains(id) {
        found.append("\(product.name) 引用了不存在的功能 \(id)")
      }
    }
    return found
  }

  private static func describe(_ error: DecodingError) -> String {
    func path(_ context: DecodingError.Context) -> String {
      let keys = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
      return keys.isEmpty ? "" : "（" + keys.joined(separator: ".") + "）"
    }
    switch error {
    case .keyNotFound(let key, let context): return "缺少 \(key.stringValue)" + path(context)
    case .typeMismatch(_, let context), .valueNotFound(_, let context): return "类型不对" + path(context)
    case .dataCorrupted(let context):
      return context.codingPath.isEmpty ? "不是有效的 JSON" : "值不能识别" + path(context)
    @unknown default: return "无法解码"
    }
  }

  // MARK: In answers

  /// The library an answer carries, and the answer without the block. Nil when there is none;
  /// a block that does not parse stays in the text.
  public static func extract(_ answer: String) -> (library: ResearchLibrary, text: String)? {
    let lines = answer.components(separatedBy: "\n")
    guard let start = lines.firstIndex(where: { opens($0) }),
      let end = lines[(start + 1)...].firstIndex(where: {
        let line = $0.trimmingCharacters(in: .whitespaces)
        return line.count >= 3 && line.allSatisfy { $0 == "`" }
      }),
      let library = try? parse(Data(lines[(start + 1)..<end].joined(separator: "\n").utf8))
    else { return nil }
    let text = (lines[..<start] + lines[(end + 1)...]).joined(separator: "\n")
    return (library, text.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  private static func opens(_ line: String) -> Bool {
    let line = line.trimmingCharacters(in: .whitespaces)
    return line.hasPrefix("```") && line.drop { $0 == "`" } == fence
  }

  /// What an Agent is told so its answer can be read back.
  static let instructions = """
    Compare the products feature by feature and end the report with exactly one fenced code block
    whose language is `loom-library`, containing one JSON object:
    {"format":"loom-library/1","title":"topic","summary":"one sentence","updated":"YYYY-MM-DD",
     "groups":[{"id":"g1","title":"group"}],
     "features":[{"id":"F01","title":"feature","group":"g1","summary":"optional"}],
     "products":[{"id":"p1","name":"name","url":"https://…","tags":["type","platform"],"summary":"one sentence",
      "features":{"F01":{"status":"yes|partial|no|unknown","how":"how this product does it","sources":["https://…"]}}}]}
    Every product needs tags. Give every yes or partial finding a concrete `how` (one or two
    sentences on the actual mechanism) and at least one source you opened. Use `no` only when a source says so, otherwise
    `unknown`. If the project itself is one of the products, give it "self":true. Keep the prose
    before the block to the conclusions; do not repeat the table there, and say a status in words
    instead of writing its code.
    """
}
