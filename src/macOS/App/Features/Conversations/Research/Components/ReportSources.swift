import LoomCore
import SwiftUI

/// Everything a report rests on: project files, which open beside the report, and web pages.
struct ReportSources: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let refs: [Citation]
  let firstNumber: Int
  let links: [MarkdownWebLink]
  @State private var showsAll = false
  private static let folded = 6

  var body: some View {
    if !refs.isEmpty || !links.isEmpty {
      VStack(alignment: .leading, spacing: 2) {
        if !refs.isEmpty {
          SectionLabel(text: "项目文件 · \(refs.count)").padding(.bottom, 4)
          ForEach(Array(refs.enumerated()), id: \.element.id) { offset, ref in
            CitationRow(
              number: firstNumber + offset, ref: ref,
              active: workspace.source?.turn == turn.id && workspace.source?.title == ref.id
            ) { workspace.openSource(turn, ref) }
            .accessibilityLabel(ref.id)
          }
        }
        if !links.isEmpty {
          SectionLabel(text: "网页 · \(links.count)").padding(.bottom, 4).padding(.top, refs.isEmpty ? 0 : 10)
          let shown = showsAll || links.count <= Self.folded + 2 ? links : Array(links.prefix(Self.folded))
          ForEach(shown) { row($0) }
          if shown.count < links.count {
            Button("显示其余 \(links.count - shown.count) 个网页") { showsAll = true }
              .buttonStyle(.loom(.ghost, small: true)).padding(.top, 2)
          }
        }
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .card()
    }
  }

  private func row(_ link: MarkdownWebLink) -> some View {
    Link(destination: link.url) {
      HStack(spacing: 8) {
        Image(systemName: "globe").font(.system(size: 11)).foregroundStyle(Palette.text3).frame(width: 20)
        Text(link.title).font(Typo.ui).foregroundStyle(Palette.text).lineLimit(1).truncationMode(.tail)
        Spacer(minLength: 6)
        Text(address(link.url))
          .font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1).truncationMode(.middle)
          .frame(maxWidth: 260, alignment: .trailing)
        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.text3)
      }
    }
    .buttonStyle(RowButtonStyle())
    .help(link.url.absoluteString)
  }
}

private func address(_ url: URL) -> String {
  let path = url.path(percentEncoded: false)
  return (url.host() ?? "").replacingOccurrences(of: "www.", with: "") + (path == "/" ? "" : path)
}

/// The product library a report ends with.
struct LibraryCard: View {
  @ObservedObject var workspace: Workspace
  let library: ResearchLibrary
  let turn: Turn
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "books.vertical").font(.system(size: 18)).foregroundStyle(Palette.accent)
      VStack(alignment: .leading, spacing: 3) {
        Text(library.title).font(Typo.uiMedium).lineLimit(1)
        Text("资料库 · \(library.others.count) 个产品 · \(library.features.count) 个功能")
          .font(Typo.caption).foregroundStyle(Palette.text2)
      }
      Spacer(minLength: 8)
      Button("存为文件…") { workspace.exportLibrary(library) }.buttonStyle(.loom(small: true))
        .help("存进项目后可以手工修改，也能和代码一起提交")
      Button("打开") { workspace.openLibrary(turn: turn.id) }.buttonStyle(.loom(.primary, small: true))
        .accessibilityIdentifier("report-library")
    }
    .padding(14)
    .card()
  }
}

/// Shown under a plan: accept it, or say what to change in the composer.
struct PlanCard: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "list.bullet.clipboard").foregroundStyle(Palette.accent)
      Text("要调整就在下方直接说，计划会重新列出。").font(Typo.ui).foregroundStyle(Palette.text2)
      Spacer(minLength: 8)
      Button("按计划开始") { workspace.startPlan(turn) }
        .buttonStyle(.loom(.primary, small: true))
        .disabled(workspace.selectedAgent?.available != true || workspace.selected.map(workspace.active.contains) == true)
        .accessibilityIdentifier("plan-start")
    }
    .padding(12)
    .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
  }
}
