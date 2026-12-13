import AppKit
import LoomCore
import SwiftUI

/// Research reads like a report next to its sources: questions and reports on the left,
/// the verified source lines of the selected reference on the right.
struct ResearchPage: View {
  @ObservedObject var workspace: Workspace
  @State private var citations = [String: [Citation]]()
  @State private var ratio: CGFloat = 0.56
  private var loadKey: String {
    (workspace.selected ?? "") + workspace.turns.map { $0.id + $0.status }.joined()
  }
  var body: some View {
    VStack(spacing: 0) {
      ConversationHeader(workspace: workspace)
      if workspace.turns.isEmpty {
        EmptyState(workspace: workspace)
        ComposerDock(workspace: workspace, width: Theme.reportWidth)
      } else {
        GeometryReader { geo in
          HStack(spacing: 0) {
            VStack(spacing: 0) {
              report
              ComposerDock(workspace: workspace, width: Theme.reportWidth)
            }
            .frame(width: max(420, min(geo.size.width - 320, geo.size.width * ratio)))
            SplitHandle(ratio: $ratio, total: geo.size.width)
            SourcePane(workspace: workspace, citations: citations)
              .frame(maxWidth: .infinity)
          }
        }
      }
    }
    .environment(\.agentSkin, workspace.activeAgent.skin)
    .task(id: loadKey) { load() }
  }

  private func load() {
    guard let db = workspace.db else { return }
    var next = [String: [Citation]]()
    for turn in workspace.turns { next[turn.id] = (try? db.citations(turn.id)) ?? [] }
    citations = next
  }

  private var report: some View {
    ScrollToBottom(workspace: workspace) {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(Array(workspace.turns.enumerated()), id: \.element.id) { index, turn in
          if index > 0 {
            Rectangle().fill(Palette.line).frame(height: 1).padding(.vertical, 28)
          }
          ReportSection(
            workspace: workspace, index: index + 1, snapshot: workspace.timelines[index],
            refs: citations[turn.id] ?? [],
            firstNumber: workspace.turns.prefix(index).reduce(1) { $0 + (citations[$1.id]?.count ?? 0) },
            isLast: index == workspace.turns.count - 1)
          .id(turn.id)
          .trackTranscriptTurn(turn.id)
        }
      }
      .frame(maxWidth: Theme.reportWidth)
      .padding(.horizontal, 36)
      .padding(.vertical, 28)
      .frame(maxWidth: .infinity)
    }
  }
}

/// One question of a research and its report.
private struct ReportSection: View {
  @ObservedObject var workspace: Workspace
  let index: Int
  let snapshot: TurnSnapshot
  private var turn: Turn { snapshot.turn }
  let refs: [Citation]
  let firstNumber: Int
  let isLast: Bool
  @State private var showTools = false
  private var agent: Agent { workspace.item?.agent ?? workspace.agent }
  var body: some View {
    let tools = ToolActivitySummary(snapshot)
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text("Q\(index)")
          .font(Typo.monoSmall.weight(.bold))
          .foregroundStyle(agent.tint)
          .padding(.horizontal, 6)
          .frame(height: 20)
          .background(agent.skin.soft, in: RoundedRectangle(cornerRadius: 5))
        Text(turn.question)
          .font(Typo.heading)
          .lineSpacing(3)
          .textSelection(.enabled)
      }
      HStack(spacing: 8) {
        AgentAvatar(agent: agent, size: 18)
        Text(agent.name).font(Typo.caption.weight(.medium)).foregroundStyle(agent.tint)
        if !tools.entries.isEmpty { ToolActivity(tools: tools, open: $showTools) }
        Spacer(minLength: 0)
      }
      if showTools && snapshot.legacy { ToolList(tools: tools.entries) }
      if !snapshot.legacy {
        ForEach(snapshot.tools, id: \.id) { tool in
          ToolCard(tool: tool, expandAll: showTools)
        }
      }
      if turn.answer.isEmpty && turn.status == "running" { Thinking(agent: agent, activity: tools.entries.last, since: turn.metrics?.started) }
      if !turn.answer.isEmpty {
        AnswerText(text: turn.answer) { url in
          if let ref = refs.first(where: { $0.matches(url) }) {
            workspace.openSource(turn, ref)
          } else {
            workspace.source = SourcePreview(
              turn: turn.id, citation: nil, title: url.absoluteString, text: "这条引用未通过校验。",
              failed: true)
          }
        }
      }
      if !refs.isEmpty {
        VStack(alignment: .leading, spacing: 2) {
          SectionLabel(text: "引用 · \(refs.count)").padding(.bottom, 4)
          ForEach(Array(refs.enumerated()), id: \.element.id) { offset, ref in
            CitationRow(
              number: firstNumber + offset, ref: ref,
              active: workspace.source?.turn == turn.id && workspace.source?.title == ref.id
            ) { workspace.openSource(turn, ref) }
            .accessibilityLabel(ref.id)
          }
        }
        .padding(10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.line, lineWidth: 1))
      }
      TurnFooter(workspace: workspace, turn: turn, isLast: isLast)
    }
  }
}

/// Numbered reference: file, line range and verification state.
struct CitationRow: View {
  let number: Int
  let ref: Citation
  let active: Bool
  let open: () -> Void
  var body: some View {
    Button(action: open) {
      HStack(spacing: 8) {
        Text("\(number)")
          .font(Typo.monoSmall.weight(.semibold))
          .foregroundStyle(active ? .white : Palette.accent)
          .frame(width: 20, height: 18)
          .background(active ? Palette.accent : Palette.accentSoft, in: RoundedRectangle(cornerRadius: 4))
        Text(ref.path).font(Typo.monoSmall).lineLimit(1).truncationMode(.head)
        Text(range).font(Typo.monoSmall).foregroundStyle(Palette.text3)
        Spacer(minLength: 6)
        if !ref.verified {
          Label("未校验", systemImage: "exclamationmark.triangle.fill")
            .font(Typo.caption)
            .foregroundStyle(Palette.warning)
        }
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
          .foregroundStyle(Palette.text3)
      }
    }
    .buttonStyle(RowButtonStyle(selected: active))
    .help(ref.verified ? "在右侧查看源码" : "引用未通过校验")
  }
  private var range: String {
    ref.firstLine == ref.lastLine ? "L\(ref.firstLine)" : "L\(ref.firstLine)–\(ref.lastLine)"
  }
}

/// Drag handle between the report and the source pane.
private struct SplitHandle: View {
  @Binding var ratio: CGFloat
  let total: CGFloat
  @State private var start: CGFloat?
  @State private var hovering = false
  var body: some View {
    Rectangle()
      .fill(hovering || start != nil ? Palette.accent.opacity(0.6) : Palette.line)
      .frame(width: hovering || start != nil ? 2 : 1)
      .frame(width: 9)
      .contentShape(Rectangle())
      .onHover { inside in
        hovering = inside
        if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
      }
      .gesture(
        DragGesture(minimumDistance: 1)
          .onChanged { value in
            let origin = start ?? ratio
            if start == nil { start = ratio }
            ratio = min(0.72, max(0.38, origin + value.translation.width / max(total, 1)))
          }
          .onEnded { _ in start = nil }
      )
      .accessibilityHidden(true)
  }
}

/// Right-hand pane: the selected reference's lines, or an index of every reference.
private struct SourcePane: View {
  @ObservedObject var workspace: Workspace
  let citations: [String: [Citation]]
  private var all: [(turn: Turn, ref: Citation, number: Int)] {
    var number = 0
    return workspace.turns.flatMap { turn in
      (citations[turn.id] ?? []).map { ref in
        number += 1
        return (turn, ref, number)
      }
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      if let source = workspace.source {
        header(source)
        if source.changed || source.failed {
          NoticeBanner(
            text: source.failed ? "无法读取这段引用。" : "文件在报告生成后已修改，以下为当前内容。",
            tint: source.failed ? Palette.danger : Palette.warning
          )
          .padding(12)
        }
        code(source)
      } else {
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            Text("源码对照").font(Typo.uiMedium)
            Text("点击报告中的引用，在这里查看校验后的源码行").font(Typo.caption).foregroundStyle(Palette.text2)
          }
          Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        if all.isEmpty {
          VStack(spacing: 8) {
            Image(systemName: "text.page.badge.magnifyingglass").font(.system(size: 24))
              .foregroundStyle(Palette.text3)
            Text("这份报告还没有源码引用").font(Typo.ui).foregroundStyle(Palette.text2)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          index
        }
      }
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Palette.surface)
  }

  private var index: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 2) {
        SectionLabel(text: "全部引用 · \(all.count)").padding(.horizontal, 10).padding(.bottom, 4)
        ForEach(all, id: \.number) { entry in
          CitationRow(number: entry.number, ref: entry.ref, active: false) {
            workspace.openSource(entry.turn, entry.ref)
          }
          .accessibilityLabel("查看 " + entry.ref.id)
        }
      }
      .padding(12)
    }
  }

  private func header(_ source: SourcePreview) -> some View {
    let path = source.citation?.path ?? source.title
    let name = (path as NSString).lastPathComponent
    let folder = (path as NSString).deletingLastPathComponent
    return HStack(spacing: 10) {
      Image(systemName: "doc.text").font(.system(size: 14)).foregroundStyle(Palette.text2)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(name).font(Typo.uiMedium).lineLimit(1)
          if let ref = source.citation {
            Text(ref.firstLine == ref.lastLine ? "L\(ref.firstLine)" : "L\(ref.firstLine)–\(ref.lastLine)")
              .font(Typo.monoSmall)
              .foregroundStyle(Palette.accent)
          }
        }
        if !folder.isEmpty {
          Text(folder).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1).truncationMode(.head)
        }
      }
      Spacer(minLength: 8)
      if let ref = source.citation, !source.failed {
        MetaChip(
          text: ref.verified ? "已校验" : "未校验",
          symbol: ref.verified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill",
          tint: ref.verified ? Palette.success : Palette.warning)
      }
      if let ref = source.citation, let root = workspace.projectPath {
        Button {
          NSWorkspace.shared.open(URL(fileURLWithPath: root).appendingPathComponent(ref.path))
        } label: {
          Image(systemName: "arrow.up.forward.app")
        }
        .buttonStyle(.icon)
        .help("用默认应用打开文件")
      }
      Button {
        copyToPasteboard(source.text)
      } label: {
        Image(systemName: "doc.on.doc")
      }
      .buttonStyle(.icon)
      .help("复制源码")
      Button {
        workspace.source = nil
      } label: {
        Image(systemName: "xmark")
      }
      .buttonStyle(.icon)
      .help("关闭，返回引用索引")
      .accessibilityLabel("关闭源码")
      .accessibilityIdentifier("source-done")
    }
    .padding(.horizontal, 14)
    .frame(height: 56)
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
  }

  private func code(_ source: SourcePreview) -> some View {
    let lines = source.text.components(separatedBy: "\n")
    let first = source.failed ? nil : source.citation?.firstLine
    let gutter = CGFloat(String((first ?? 0) + lines.count).count) * 8 + 16
    return GeometryReader { proxy in
    ScrollView([.vertical, .horizontal]) {
      VStack(alignment: .leading, spacing: 0) {
        ForEach(Array(lines.enumerated()), id: \.offset) { offset, line in
          HStack(spacing: 0) {
            if let first {
              Text("\(first + offset)")
                .font(Typo.monoSmall)
                .foregroundStyle(Palette.text3)
                .frame(width: gutter, alignment: .trailing)
                .padding(.trailing, 14)
            }
            Text(line.isEmpty ? " " : line)
              .font(Typo.mono)
              .textSelection(.enabled)
              .fixedSize()
              .padding(.trailing, 24)
          }
          .frame(maxWidth: .infinity, minHeight: 21, alignment: .leading)
          .background(first == nil ? Color.clear : Palette.accentSoft.opacity(0.6))
          .overlay(alignment: .leading) {
            if first != nil { Rectangle().fill(Palette.accent).frame(width: 2) }
          }
        }
      }
      .padding(.vertical, 14)
      .padding(.leading, first == nil ? 14 : 0)
      .frame(minWidth: proxy.size.width, alignment: .leading)
    }
    }
    .background(Palette.sunken)
  }
}
