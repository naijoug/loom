import LoomCore
import SwiftUI

/// How a research question should be done: plan first, report or comparison, and which sources.

extension ResearchBrief {
  /// Short names of everything that differs from a plain report.
  var labels: [(text: String, symbol: String)] {
    var labels = [(text: String, symbol: String)]()
    if planFirst { labels.append(("先列计划", "list.bullet.clipboard")) }
    if form == .library { labels.append(("产品对比", "square.grid.3x3")) }
    if sources == .project { labels.append(("只看项目", "folder")) }
    if sources == .web { labels.append(("只看网页", "globe")) }
    if !sites.isEmpty && sources != .project { labels.append((sites, "link")) }
    return labels
  }
}

/// The brief a question was asked with.
struct BriefChips: View {
  let brief: ResearchBrief
  var body: some View {
    if !brief.labels.isEmpty {
      FlowLayout(spacing: 5) {
        ForEach(brief.labels, id: \.symbol) { MetaChip(text: $0.text, symbol: $0.symbol) }
      }
    }
  }
}

struct BriefChoice: View {
  @ObservedObject var workspace: Workspace
  private var brief: ResearchBrief { workspace.brief }

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: brief.labels.isEmpty ? "研究方式" : brief.labels.map(\.text).joined(separator: " · "),
        symbol: "slider.horizontal.3", tint: brief.labels.isEmpty ? nil : Palette.accent),
      id: "composer-brief", help: "是否先列计划、结果形式和资料来源。研究只读取，不修改项目。"
    ) { _ in
      PickerPanel(title: "研究方式", footer: "研究只读取资料，不会修改项目。", width: 330) {
        VStack(alignment: .leading, spacing: 14) {
          Toggle(isOn: binding(\.planFirst)) {
            VStack(alignment: .leading, spacing: 2) {
              Text("先列计划").font(Typo.uiMedium)
              Text("确认要回答的问题和范围后再开始").font(Typo.caption).foregroundStyle(Palette.text2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .toggleStyle(.switch).controlSize(.small)
          .accessibilityIdentifier("brief-plan")
          field("结果", brief.form == .library ? "报告之外，再把产品和功能整理进资料库" : "先给结论，再列依据和来源") {
            Picker("", selection: binding(\.form)) {
              Text("报告").tag(ResearchBrief.Form.report)
              Text("产品对比").tag(ResearchBrief.Form.library)
            }
            .accessibilityIdentifier("brief-form")
          }
          field("来源", nil) {
            Picker("", selection: binding(\.sources)) {
              Text("都可以").tag(ResearchBrief.Sources.any)
              Text("只看项目").tag(ResearchBrief.Sources.project)
              Text("只看网页").tag(ResearchBrief.Sources.web)
            }
            .accessibilityIdentifier("brief-sources")
          }
          if brief.sources != .project {
            field("只看这些网站", nil) {
              TextField("可不填，例如 github.com docs.swift.org", text: binding(\.sites))
                .textFieldStyle(.roundedBorder).font(Typo.ui)
                .accessibilityIdentifier("brief-sites")
            }
          }
        }
        .padding(8)
      }
    }
  }

  private func binding<Value>(_ path: WritableKeyPath<ResearchBrief, Value>) -> Binding<Value> {
    Binding(get: { workspace.brief[keyPath: path] }, set: { workspace.brief[keyPath: path] = $0 })
  }

  private func field<Control: View>(
    _ title: String, _ note: String?, @ViewBuilder control: () -> Control
  ) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(title).font(Typo.caption).foregroundStyle(Palette.text2)
      control().pickerStyle(.segmented).labelsHidden()
      if let note { Text(note).font(Typo.caption).foregroundStyle(Palette.text3) }
    }
  }
}
