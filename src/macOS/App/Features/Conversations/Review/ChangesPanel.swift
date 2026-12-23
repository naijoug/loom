import LoomCore
import SwiftUI

/// The review panel: what a turn changed (undo, redo) or what the project has not committed
/// (commit), one file's diff at a time, with line comments and the project's checks below.
struct ChangesPanel: View {
  enum Scope: Hashable { case turn, project }
  @ObservedObject var workspace: Workspace
  /// Nil when opened from the header: only uncommitted changes are shown.
  let turn: Turn?
  @Environment(\.dismiss) private var dismiss
  @State private var scope: Scope
  @State private var files = [FileChange]()
  @State private var branch: String?
  @State private var selected: String?
  @State private var rows: [DiffRow]?
  @State private var tooLarge = false
  @State private var failure: String?
  @State private var loading = true
  @State private var working = false
  @State private var notice: (text: String, good: Bool)?
  /// Files left out of the commit; new ones are included until unticked.
  @State private var excluded = Set<String>()
  @State private var message = ""

  init(workspace: Workspace, turn: Turn?) {
    self.workspace = workspace
    self.turn = turn
    _scope = State(initialValue: turn == nil ? .project : .turn)
  }

  private var running: Bool { workspace.turns.last?.status == "running" }

  var body: some View {
    VStack(spacing: 0) {
      header
      Divider()
      HStack(spacing: 0) {
        VStack(spacing: 0) {
          fileList
          if scope == .project, !files.isEmpty { commitBox }
        }
        .frame(width: 300)
        Divider()
        VStack(spacing: 0) {
          if let file = files.first(where: { $0.path == selected }) { fileBar(file) }
          diff
        }
      }
      if let notice {
        NoticeBanner(
          text: notice.text, symbol: notice.good ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
          tint: notice.good ? Palette.success : Palette.warning
        ) {
          Button { self.notice = nil } label: { Image(systemName: "xmark") }
            .buttonStyle(.icon).accessibilityLabel("关闭提示")
        }
        .padding(10)
      }
      Divider()
      footer
    }
    .frame(minWidth: 860, idealWidth: 1040, minHeight: 540, idealHeight: 700)
    .background(Palette.surface)
    .task(id: scope) { await load() }
    .onChange(of: selected) { Task { await loadPatch() } }
  }

  // MARK: Header

  private var header: some View {
    HStack(spacing: 10) {
      if turn != nil, workspace.projectChangesSupported, workspace.reviewProject != nil {
        Picker("范围", selection: $scope) {
          Text("本回合").tag(Scope.turn)
          Text("未提交").tag(Scope.project)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
        .accessibilityIdentifier("changes-scope")
      } else {
        Text(turn == nil ? "未提交的改动" : "本回合改动").font(Typo.heading)
      }
      Text(scope == .turn ? turn?.question ?? "" : place)
        .font(Typo.caption).foregroundStyle(Palette.text2).lineLimit(1)
      Spacer()
      Group {
        Text("\(files.count) 个文件").foregroundStyle(Palette.text2)
        Text("+\(files.compactMap(\.additions).reduce(0, +))").foregroundStyle(Palette.success)
        Text("−\(files.compactMap(\.deletions).reduce(0, +))").foregroundStyle(Palette.danger)
      }
      .font(Typo.caption.weight(.medium)).monospacedDigit()
      if scope == .turn, workspace.revertSupported { undoButtons }
      Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
        .buttonStyle(.icon).help("刷新").accessibilityLabel("刷新")
      Button("完成") { dismiss() }.buttonStyle(.loom()).keyboardShortcut(.cancelAction)
    }
    .padding(14)
  }

  /// Where the uncommitted files are: the worktree, if it is one, and the branch.
  private var place: String {
    let tree = workspace.project(workspace.reviewProject).flatMap { $0.worktree == nil ? nil : $0.name }
    return [tree.map { "Worktree \($0)" }, branch.map { "分支 \($0)" }].compactMap { $0 }
      .joined(separator: " · ")
  }

  @ViewBuilder private var undoButtons: some View {
    let applied = files.contains { $0.state == "applied" }
    let undone = files.contains { $0.state == "undone" }
    if undone {
      Button("全部恢复") { revert(nil, redo: true) }.buttonStyle(.loom())
        .disabled(running || working).help("把已撤销的文件恢复成这一回合的结果")
        .accessibilityIdentifier("redo-turn")
    }
    if applied {
      Button("全部撤销") { revert(nil, redo: false) }.buttonStyle(.loom(.danger))
        .disabled(running || working)
        .help(running ? "回合运行时不能撤销" : "把文件恢复到这一回合之前；之后又改过的文件会保留，撤销后可以恢复")
        .accessibilityIdentifier("undo-turn")
    }
  }

  // MARK: Files

  private var fileList: some View {
    List(files, selection: $selected) { file in
      HStack(spacing: 6) {
        if scope == .project {
          Toggle(
            "提交 \(file.path)",
            isOn: Binding(
              get: { !excluded.contains(file.path) && file.status != "conflicted" },
              set: { if $0 { excluded.remove(file.path) } else { excluded.insert(file.path) } })
          )
          .toggleStyle(.checkbox).labelsHidden().disabled(file.status == "conflicted")
        }
        Text(file.status.badge).font(Typo.monoSmall.weight(.bold))
          .foregroundStyle(file.status.color).frame(width: 14)
        Text(file.path).font(Typo.monoSmall).lineLimit(1).truncationMode(.head)
          .strikethrough(file.state == "undone").foregroundStyle(
            file.state == "undone" ? Palette.text3 : Palette.text)
        Spacer(minLength: 4)
        if workspace.comments.contains(where: { $0.path == file.path }) {
          Image(systemName: "text.bubble.fill").font(.system(size: 9)).foregroundStyle(Palette.accent)
        }
        Text(counts(file)).font(Typo.caption).foregroundStyle(Palette.text3).monospacedDigit()
      }
      .tag(file.path)
      .help(file.path)
      .contextMenu {
        Button("复制路径") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(file.path, forType: .string)
        }
      }
    }
    .listStyle(.sidebar)
    .scrollContentBackground(.hidden)
    .background(Palette.sidebar)
    .overlay {
      if files.isEmpty, !loading, failure == nil {
        Text("没有未提交的改动").font(Typo.ui).foregroundStyle(Palette.text3)
      }
    }
  }

  private func counts(_ file: FileChange) -> String {
    if file.status == "conflicted" { return "冲突" }
    if file.state == "undone" { return "已撤销" }
    if file.state == "edited" { return "后又修改" }
    guard let added = file.additions, let removed = file.deletions else { return "二进制" }
    return "+\(added) −\(removed)"
  }

  // MARK: Commit

  private var chosen: [String] {
    files.filter { !excluded.contains($0.path) && $0.status != "conflicted" }.map(\.path)
  }

  private var commitBox: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField("提交说明", text: $message, axis: .vertical)
        .textFieldStyle(.loom).lineLimit(2...6)
        .accessibilityIdentifier("commit-message")
      HStack {
        let all = excluded.isDisjoint(with: files.map(\.path))
        Button(all ? "全不选" : "全选") { excluded = all ? Set(files.map(\.path)) : [] }
          .buttonStyle(.loom(.ghost, small: true))
        Spacer()
        Button(working ? "正在提交…" : "提交 \(chosen.count) 个文件") { commit() }
          .buttonStyle(.loom(.primary, small: true))
          .disabled(
            working || running || chosen.isEmpty
              || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .help(running ? "回合运行时不能提交" : "用你自己的 Git 身份提交勾选的文件，并运行仓库的 hooks；不会推送")
          .accessibilityIdentifier("commit")
      }
    }
    .padding(10)
    .overlay(alignment: .top) { Divider() }
  }

  // MARK: Diff

  private func fileBar(_ file: FileChange) -> some View {
    HStack(spacing: 8) {
      Text(file.path).font(Typo.monoSmall).lineLimit(1).truncationMode(.head).textSelection(.enabled)
      Spacer()
      if scope == .turn, workspace.revertSupported {
        if file.state == "applied" {
          Button("撤销这个文件") { revert([file.path], redo: false) }
            .buttonStyle(.loom(.ghost, small: true)).disabled(running || working)
        } else if file.state == "undone" {
          Button("恢复这个文件") { revert([file.path], redo: true) }
            .buttonStyle(.loom(.ghost, small: true)).disabled(running || working)
        } else if file.state == "edited" {
          Text("回合之后又被修改，不能撤销").font(Typo.caption).foregroundStyle(Palette.text3)
        }
      }
    }
    .padding(.horizontal, 12).frame(height: 34)
    .overlay(alignment: .bottom) { Divider() }
  }

  private var diff: some View {
    ScrollView {
      Group {
        if let failure {
          Text(failure).foregroundStyle(Palette.text2).textSelection(.enabled).padding(14)
        } else if tooLarge {
          Text("这个文件的差异超过 512 KB，不在此显示。").foregroundStyle(Palette.text2).padding(14)
        } else if let rows, let selected {
          if rows.isEmpty {
            Text("二进制文件或仅权限变化，没有文本差异。").foregroundStyle(Palette.text2).padding(14)
          } else {
            ReviewDiff(workspace: workspace, path: selected, rows: rows)
          }
        } else if loading {
          RunningDots(size: 4).padding(14)
        }
      }
      .font(Typo.ui)
      .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    .id(selected)
    .background(Palette.sunken)
  }

  // MARK: Footer

  private var footer: some View {
    HStack(spacing: 10) {
      if workspace.checksSupported, workspace.reviewProject != nil {
        ProjectChecksBar(workspace: workspace) {
          workspace.handToAgent($0)
          dismiss()
        }
      }
      Spacer()
      if workspace.comments.isEmpty {
        Text("点行号可添加评论").font(Typo.caption).foregroundStyle(Palette.text3)
      } else {
        Button("清除评论") { workspace.comments = [] }.buttonStyle(.loom(.ghost, small: true))
        Button("把 \(workspace.comments.count) 条评论放入输入框") {
          workspace.sendCommentsToComposer()
          dismiss()
        }
        .buttonStyle(.loom(.primary, small: true))
        .accessibilityIdentifier("send-comments")
      }
    }
    .padding(.horizontal, 14).padding(.vertical, 8)
  }

  // MARK: Loading and actions

  private func load() async {
    loading = true
    failure = nil
    let scope = scope, turn = turn?.id, project = workspace.reviewProject
    do {
      let found: [FileChange]
      if scope == .turn, let turn {
        found = try await workspace.background { try $0.changes(turn, states: true).files }
      } else {
        guard let project else { return }
        let changes = try await workspace.background { try $0.projectChanges(project) }
        found = changes.files
        branch = changes.branch ?? "（游离）"
      }
      guard scope == self.scope else { return }
      files = found
      if !found.contains(where: { $0.path == selected }) { selected = found.first?.path }
      await loadPatch()
    } catch {
      guard scope == self.scope else { return }
      files = []
      failure = error.localizedDescription
    }
    loading = false
  }

  private func loadPatch() async {
    rows = nil
    tooLarge = false
    guard let path = selected else { return }
    let scope = scope, turn = turn?.id, project = workspace.reviewProject
    do {
      let (patch, large) = try await workspace.background { db -> (String?, Bool) in
        if scope == .turn, let turn {
          let c = try db.changes(turn, path: path)
          return (c.patch, c.tooLarge)
        }
        guard let project else { return (nil, false) }
        let c = try db.projectChanges(project, path: path)
        return (c.patch, c.tooLarge)
      }
      guard path == selected, scope == self.scope else { return }
      failure = nil
      rows = DiffRow.parse(patch ?? "")
      tooLarge = large
    } catch {
      if path == selected, scope == self.scope { failure = error.localizedDescription }
    }
  }

  private func revert(_ paths: [String]?, redo: Bool) {
    guard let turn else { return }
    working = true
    Task {
      do {
        let result = try await workspace.revert(turn.id, paths: paths, redo: redo)
        let done = "\(redo ? "已恢复" : "已撤销") \(result.restored.count) 个文件"
        notice = result.conflicts.isEmpty
          ? (done, true)
          : (
            done + "；保留 \(result.conflicts.count) 个："
              + result.conflicts.prefix(4).map { "\($0.path)（\($0.reason)）" }.joined(separator: "、"), false
          )
        await load()
      } catch { notice = (error.localizedDescription, false) }
      working = false
    }
  }

  private func commit() {
    guard let project = workspace.reviewProject else { return }
    let message = message, paths = chosen
    working = true
    Task {
      do {
        let commit = try await workspace.background {
          try $0.commit(project, message: message, paths: paths)
        }
        notice = ("已提交 \(commit.id) · \(commit.summary)", true)
        self.message = ""
        await load()
      } catch { notice = (error.localizedDescription, false) }
      working = false
    }
  }
}

extension String {
  fileprivate var badge: String {
    ["added": "A", "deleted": "D", "typeChanged": "T", "untracked": "?", "conflicted": "!"][self] ?? "M"
  }
  fileprivate var color: Color {
    switch self {
    case "added", "untracked": Palette.success
    case "deleted", "conflicted": Palette.danger
    default: Palette.warning
    }
  }
}
