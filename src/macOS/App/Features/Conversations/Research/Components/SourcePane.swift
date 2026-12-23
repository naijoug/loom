import AppKit
import LoomCore
import SwiftUI

/// Resizable side pane that shows the source lines behind a citation.

/// Drag handle between the report and the source pane.
struct SplitHandle: View {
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

/// The selected reference's lines, with steps to the previous and next one.
struct SourcePane: View {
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
      }
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Palette.surface)
  }

  /// Steps through every reference of the conversation in reading order.
  @ViewBuilder private func stepper(_ source: SourcePreview) -> some View {
    let all = all
    if let at = all.firstIndex(where: { $0.turn.id == source.turn && $0.ref.id == source.title }),
      all.count > 1
    {
      HStack(spacing: 0) {
        step("chevron.left", "上一处引用", at > 0 ? all[at - 1] : nil)
        Text("\(at + 1) / \(all.count)").font(Typo.caption).monospacedDigit()
          .foregroundStyle(Palette.text2).fixedSize()
        step("chevron.right", "下一处引用", at + 1 < all.count ? all[at + 1] : nil)
      }
    }
  }

  private func step(
    _ symbol: String, _ title: String, _ target: (turn: Turn, ref: Citation, number: Int)?
  ) -> some View {
    Button {
      if let target { workspace.openSource(target.turn, target.ref) }
    } label: {
      Image(systemName: symbol)
    }
    .buttonStyle(.icon)
    .disabled(target == nil)
    .opacity(target == nil ? 0.35 : 1)
    .help(title)
    .accessibilityLabel(title)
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
      .layoutPriority(1)
      Spacer(minLength: 4)
      if let ref = source.citation, !source.failed {
        Image(systemName: ref.verified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
          .font(.system(size: 12))
          .foregroundStyle(ref.verified ? Palette.success : Palette.warning)
          .help(ref.verified ? "文件和行号已校验" : "这条引用未通过校验")
          .accessibilityLabel(ref.verified ? "已校验" : "未校验")
      }
      stepper(source)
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
      .help("关闭源码")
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
