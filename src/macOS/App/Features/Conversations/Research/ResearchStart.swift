import LoomCore
import SwiftUI

/// The kinds of research to begin with on an empty Research page. Picking one sets how it is
/// done and writes a first question to edit.
struct ResearchStart: View {
  @ObservedObject var workspace: Workspace

  private struct Kind: Identifiable {
    let id, title, symbol, detail, question: String
    let brief: ResearchBrief
  }
  private static let kinds = [
    Kind(
      id: "project", title: "读懂项目", symbol: "folder.badge.gearshape",
      detail: "只看项目文件，每处引用都能对照源码",
      question: "这个项目的整体架构是什么？主要模块之间怎样协作？", brief: ResearchBrief(sources: .project)),
    Kind(
      id: "topic", title: "查一个主题", symbol: "globe",
      detail: "先列计划给你确认，再查网页写报告",
      question: "我想了解：\n用来决定：", brief: ResearchBrief(planFirst: true, sources: .web)),
    Kind(
      id: "library", title: "对比产品", symbol: "square.grid.3x3",
      detail: "逐项比较功能和做法，结果进资料库",
      question: Workspace.comparison, brief: ResearchBrief(planFirst: true, form: .library)),
  ]

  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 10) {
        ForEach(Self.kinds) { kind in card(kind) }
      }
      .fixedSize(horizontal: false, vertical: true)
      if workspace.librarySupported {
        Button { workspace.page = .library } label: { Label("查看已有的资料库", systemImage: "books.vertical") }
          .buttonStyle(.loom(.ghost, small: true))
          .accessibilityIdentifier("research-library")
      }
    }
  }

  private func card(_ kind: Kind) -> some View {
    let selected = !workspace.draft.isEmpty && workspace.brief == kind.brief
    return Button { choose(kind) } label: {
      VStack(alignment: .leading, spacing: 6) {
        Image(systemName: kind.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.accent)
          .frame(height: 20)
        Text(kind.title).font(Typo.uiMedium)
        Text(kind.detail).font(Typo.caption).foregroundStyle(Palette.text2).lineSpacing(2)
          .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
      }
      .padding(12)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .card()
      .overlay {
        RoundedRectangle(cornerRadius: Theme.cardCorner)
          .strokeBorder(Palette.accent.opacity(selected ? 0.7 : 0), lineWidth: 1)
      }
      .contentShape(RoundedRectangle(cornerRadius: Theme.cardCorner))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("research-kind-" + kind.id)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  /// Text the user wrote stays; only an untouched starter question is replaced.
  private func choose(_ kind: Kind) {
    if workspace.draft.isEmpty || Self.kinds.contains(where: { $0.question == workspace.draft }) {
      workspace.draft = kind.question
    }
    workspace.brief = kind.brief
    workspace.focusRequest += 1
  }
}
