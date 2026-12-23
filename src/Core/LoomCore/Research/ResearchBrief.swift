import Foundation

// How the user wants a question researched: plan first or not, report or product comparison, and
// which sources. It travels as readable lines under the question, so it needs no storage of its
// own, shows up in the CLI, and survives a retry or an edit.

public struct ResearchBrief: Equatable, Sendable {
  public enum Form: String, Sendable, CaseIterable { case report, library }
  public enum Sources: String, Sendable, CaseIterable { case any, project, web }
  public var planFirst = false
  public var form = Form.report
  public var sources = Sources.any
  /// Domains or places to stay within, as the user typed them.
  public var sites = ""

  public init(planFirst: Bool = false, form: Form = .report, sources: Sources = .any, sites: String = "") {
    self.planFirst = planFirst
    self.form = form
    self.sources = sources
    self.sites = sites
  }

  private static let plan = "- 步骤：先列调研计划，等我确认后再开始"
  private static let library = "- 结果：产品功能资料库"
  private static let project = "- 来源：只看项目文件"
  private static let web = "- 来源：只看网页"
  private static let sitesPrefix = "- 只看这些网站："

  private var lines: [String] {
    var lines = [String]()
    if form == .library { lines.append(Self.library) }
    if sources == .project { lines.append(Self.project) }
    if sources == .web { lines.append(Self.web) }
    let sites = sites.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    if !sites.isEmpty && sources != .project { lines.append(Self.sitesPrefix + sites) }
    if planFirst { lines.append(Self.plan) }
    return lines
  }

  /// The question with the brief under it.
  public func apply(to question: String) -> String {
    lines.isEmpty ? question : question + "\n\n" + lines.joined(separator: "\n")
  }

  /// Splits a stored question back into what was asked and its brief.
  public static func parse(_ text: String) -> (question: String, brief: ResearchBrief) {
    var brief = ResearchBrief()
    var lines = text.components(separatedBy: "\n")
    while let line = lines.last {
      if line == plan { brief.planFirst = true }
      else if line == library { brief.form = .library }
      else if line == project { brief.sources = .project }
      else if line == web { brief.sources = .web }
      else if line.hasPrefix(sitesPrefix) { brief.sites = String(line.dropFirst(sitesPrefix.count)) }
      else { break }
      lines.removeLast()
    }
    if brief == ResearchBrief() { return (text, brief) }
    return (lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), brief)
  }

  /// Sent when the user accepts the plan: the same brief without the planning step.
  public var start: String {
    var next = self
    next.planFirst = false
    return next.apply(to: "按上面的计划开始调研。")
  }
}

func researchPrompt(_ text: String, hasProject: Bool) -> String {
  let (question, brief) = ResearchBrief.parse(text)
  var rules = [String]()
  if brief.planFirst {
    rules.append(
      """
      Do not research yet. Return only a short plan in Markdown: the questions the report will
      answer, what will be compared or read and where, and how the result will be laid out. If the
      request is ambiguous, list the points the user should decide, each with your default choice.
      """)
  } else {
    rules.append(
      """
      Return a Markdown report. Start with the conclusion in a few sentences, then use `##`
      sections for supporting evidence, sources and unresolved questions.
      """)
    if brief.form == .library { rules.append(ResearchLibrary.instructions) }
  }
  if hasProject && brief.sources != .web {
    rules.append(
      """
      Read the relevant files. Cite evidence using Markdown links [path:lines](loom-src:relative/path#L1-L3).
      Include precise line numbers. External links must be HTTP(S). Acknowledge gaps.
      """)
  }
  switch brief.sources {
  case .project: rules.append("Use only the project's files; do not search the web.")
  case .web: rules.append("Use web sources, not the project's files. Cite each claim with a Markdown link to the page you read.")
  case .any where !hasProject:
    rules.append("There is no project. State the limits of your evidence. Include external URLs only when known.")
  case .any: break
  }
  if !brief.sites.isEmpty { rules.append("Use only pages from these sites: " + brief.sites) }
  return """
    Answer the research question in its language. Work read-only.
    \(rules.joined(separator: "\n"))

    \(question)
    """
}
