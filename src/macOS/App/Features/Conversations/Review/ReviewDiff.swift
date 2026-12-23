import LoomCore
import SwiftUI

/// A file's diff with line numbers. Pointing at a line offers a comment on it; comments wait
/// with the conversation until they are placed in the composer together.
struct ReviewDiff: View {
  @ObservedObject var workspace: Workspace
  let path: String
  let rows: [DiffRow]
  private let limit = 3000
  @State private var hovered: Int?
  @State private var editing: Int?
  @State private var text = ""
  @FocusState private var focused: Bool

  var body: some View {
    let comments = Dictionary(grouping: workspace.comments.filter { $0.path == path }, by: \.row)
    LazyVStack(alignment: .leading, spacing: 0) {
      ForEach(rows.prefix(limit)) { row in
        line(row)
        ForEach(comments[row] ?? []) { comment(_: $0) }
        if editing == row.id { editor(row) }
      }
      if rows.count > limit {
        Text("还有 \(rows.count - limit) 行未显示")
          .font(Typo.caption).foregroundStyle(Palette.text3).padding(10)
      }
    }
    .padding(.vertical, 4)
    .onChange(of: path) { editing = nil }
  }

  @ViewBuilder private func line(_ row: DiffRow) -> some View {
    let tint: Color = row.kind == .added ? Palette.success : row.kind == .removed ? Palette.danger : .clear
    let quiet = row.kind == .hunk || row.kind == .note
    HStack(alignment: .top, spacing: 0) {
      Button { edit(row) } label: {
        HStack(alignment: .top, spacing: 0) {
          Group {
            Text(row.old.map(String.init) ?? "")
            Text(row.new.map(String.init) ?? "")
          }
          .font(Typo.monoSmall).foregroundStyle(Palette.text3).monospacedDigit()
          .frame(width: 38, alignment: .trailing)
          Image(systemName: "plus.bubble.fill").font(.system(size: 11)).foregroundStyle(Palette.accent)
            .opacity(!quiet && (hovered == row.id || editing == row.id) ? 1 : 0)
            .frame(width: 24, height: 16)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain).disabled(quiet)
      .help(quiet ? "" : "评论这一行")
      .accessibilityLabel("评论第 \(row.new ?? row.old ?? 0) 行").accessibilityHidden(quiet)
      Text(row.kind == .added ? "+" : row.kind == .removed ? "−" : " ")
        .font(Typo.monoSmall).foregroundStyle(tint).frame(width: 12, alignment: .leading)
      Text(row.text.isEmpty ? " " : row.text)
        .font(Typo.monoSmall)
        .foregroundStyle(quiet ? Palette.text3 : Palette.text)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, 1).padding(.trailing, 10)
    .background(row.kind == .hunk ? Palette.hover : tint.opacity(0.1))
    .contentShape(Rectangle())
    .onHover { inside in
      if inside { hovered = row.id } else if hovered == row.id { hovered = nil }
    }
  }

  private func edit(_ row: DiffRow) {
    // Clicking another line keeps what was typed for the first one.
    if let editing, let current = rows.first(where: { $0.id == editing }) { save(current) }
    editing = row.id
    text = ""
    focused = true
  }

  private func save(_ row: DiffRow) {
    let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if !body.isEmpty { workspace.comments.append(.init(path: path, row: row, text: body)) }
    editing = nil
    text = ""
  }

  private func editor(_ row: DiffRow) -> some View {
    HStack(alignment: .bottom, spacing: 8) {
      TextField("这一行需要怎么改？", text: $text, axis: .vertical)
        .textFieldStyle(.loom).lineLimit(1...6).focused($focused)
        .onSubmit { save(row) }
        .accessibilityIdentifier("review-comment-field")
      Button("取消") { editing = nil }.buttonStyle(.loom(.ghost, small: true))
      Button("添加评论") { save(row) }.buttonStyle(.loom(.primary, small: true))
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    .padding(8)
    .card()
    .padding(.leading, 100).padding(.trailing, 12).padding(.vertical, 6)
  }

  private func comment(_ comment: ReviewComment) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "text.bubble").foregroundStyle(Palette.accent)
      Text(comment.text).textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button {
        workspace.comments.removeAll { $0.id == comment.id }
      } label: { Image(systemName: "xmark") }
        .buttonStyle(.icon).help("删除评论").accessibilityLabel("删除评论")
    }
    .font(Typo.ui)
    .padding(.horizontal, 10).padding(.vertical, 4)
    .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: Theme.corner))
    .padding(.leading, 100).padding(.trailing, 12).padding(.vertical, 4)
  }
}
