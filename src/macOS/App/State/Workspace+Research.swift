import Foundation
import LoomCore
import UniformTypeIdentifiers

/// Research: how the question should be done, accepting a plan, and saving a report.

/// A section of a report in the open research.
struct ReportPlace: Equatable {
  let turn: String
  let heading: Int
}

extension Workspace {
  /// The brief of the current draft. A follow-up keeps to the same sources, and to the whole
  /// brief while the plan is still being discussed.
  var brief: ResearchBrief {
    get {
      if let chosen = briefs[draftKey] { return chosen }
      guard selected != nil, let last = turns.last else { return ResearchBrief() }
      let previous = ResearchBrief.parse(last.question).brief
      return previous.planFirst ? previous : ResearchBrief(sources: previous.sources, sites: previous.sites)
    }
    set { briefs[draftKey] = newValue }
  }

  /// What is sent for the typed text.
  func briefed(_ text: String) -> String {
    kind == .research ? brief.apply(to: text) : text
  }

  /// Opens a new Research with a question ready to edit.
  func compose(_ question: String, _ brief: ResearchBrief, project: String? = nil) {
    if kind != .research { change(.research) }
    select(nil)
    if let project, userProjects.contains(where: { $0.id == project }) { self.project = project }
    self.brief = brief
    draft = question
    focusRequest += 1
  }

  /// The user accepts the plan in the last answer.
  func startPlan(_ turn: Turn) {
    send(text: ResearchBrief.parse(turn.question).brief.start)
    if let id = selected { briefs[id] = nil }
  }

  func exportReport(_ turn: Turn) {
    let question = ResearchBrief.parse(turn.question).question
    // In a file next to the sources the citations work as ordinary relative links.
    let answer = turn.answer.replacingOccurrences(of: "](loom-src:", with: "](")
    let title = String((question.components(separatedBy: "\n").first ?? "").prefix(40))
    export(Data("> \(question.replacingOccurrences(of: "\n", with: "\n> "))\n\n\(answer)\n".utf8),
      name: (title.isEmpty ? "研究报告" : title) + ".md", type: UTType(filenameExtension: "md") ?? .plainText)
  }
}
