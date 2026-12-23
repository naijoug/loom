import LoomCore
import SwiftUI

/// Every checkout of a repository with its branch and state: merge, remove, restore, and open
/// the ones made outside Loom.
struct WorktreeManager: View {
  @ObservedObject var workspace: Workspace
  let project: String
  @Environment(\.dismiss) private var dismiss
  @State private var checkouts: [WorktreeInfo]?
  @State private var failure: String?
  @State private var notice: String?
  @State private var conflict: (tree: String, merge: WorktreeMerge)?
  @State private var removing: WorktreeInfo?
  /// Path of the checkout an action is running on.
  @State private var busy: String?

  private var removed: [Project] {
    workspace.projects.filter {
      $0.worktree?.parent == project && $0.worktree?.removed == true && $0.worktree?.gone == false
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 3) {
          Text("Worktree").font(Typo.heading)
          Text(workspace.project(project)?.name ?? "").font(Typo.caption).foregroundStyle(Palette.text2)
        }
        Spacer()
        Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
          .buttonStyle(.icon).help("刷新").accessibilityLabel("刷新")
        Button { workspace.worktreeDialog = .create(project: project, starts: false) } label: {
          Label("新建", systemImage: "plus")
        }
        .buttonStyle(.loom()).accessibilityIdentifier("worktree-new")
        Button("完成") { dismiss() }.buttonStyle(.loom(.primary)).keyboardShortcut(.cancelAction)
      }
      .padding(16)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          banners
          if let checkouts {
            ForEach(checkouts) { row($0) }
            if checkouts.count == 1 && removed.isEmpty {
              Text("还没有 Worktree。新建一个，让另一个 Agent 在自己的分支上同时工作。")
                .font(Typo.ui).foregroundStyle(Palette.text2)
                .frame(maxWidth: .infinity).padding(.vertical, 24)
            }
          } else if failure == nil {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(40)
          }
          if !removed.isEmpty {
            SectionLabel(text: "已移除").padding(.top, 8)
            ForEach(removed) { removedRow($0) }
          }
        }
        .padding(16)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .frame(width: 680, height: 460)
    .background(Palette.canvas)
    .task { await load() }
    .confirmationDialog(
      "移除 Worktree「\(removing?.name ?? "")」？",
      isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
      presenting: removing
    ) { tree in
      Button("移除，保留分支", role: (tree.changed ?? 0) > 0 ? .destructive : nil) {
        remove(tree, deleteBranch: false)
      }
      if tree.branch != nil {
        Button("移除并删除分支", role: .destructive) { remove(tree, deleteBranch: true) }
      }
      Button("取消", role: .cancel) {}
    } message: { tree in
      Text(consequences(tree))
    }
  }

  @ViewBuilder private var banners: some View {
    if let failure {
      NoticeBanner(text: failure) { closeButton { self.failure = nil } }
    }
    if let notice {
      NoticeBanner(text: notice, symbol: "checkmark.circle.fill", tint: Palette.success) {
        closeButton { self.notice = nil }
      }
    }
    if let conflict {
      NoticeBanner(
        text: "没有合并：\(conflict.merge.conflicts.count) 个文件和 \(conflict.merge.into) 冲突（\(conflict.merge.conflicts.prefix(3).joined(separator: "、"))\(conflict.merge.conflicts.count > 3 ? " 等" : "")）。两边都没有被改动。"
      ) {
        Button("让 Agent 解决") {
          dismiss()
          workspace.resolveConflicts(conflict.tree, conflict.merge)
        }
        .buttonStyle(.loom(.primary, small: true)).accessibilityIdentifier("worktree-resolve")
        closeButton { self.conflict = nil }
      }
    }
  }

  private func closeButton(_ action: @escaping () -> Void) -> some View {
    Button(action: action) { Image(systemName: "xmark") }
      .buttonStyle(IconButtonStyle(size: 20)).accessibilityLabel("关闭提示")
  }

  // MARK: Rows

  private func row(_ tree: WorktreeInfo) -> some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          CheckoutLabel(
            name: tree.main ? "项目目录" : tree.name, branch: tree.branch ?? tree.head ?? "?",
            symbol: tree.main ? "folder" : "arrow.triangle.branch")
          if tree.missing { Text("目录已不在").font(Typo.caption).foregroundStyle(Palette.warning) }
          if let changed = tree.changed, changed > 0 {
            Text("\(changed) 个文件未提交").font(Typo.caption).foregroundStyle(Palette.warning)
          }
        }
        Text(summary(tree)).font(Typo.caption).foregroundStyle(Palette.text3)
          .lineLimit(1).truncationMode(.middle).help(tree.path)
      }
      Spacer(minLength: 8)
      if busy == tree.path {
        ProgressView().controlSize(.small)
      } else {
        actions(tree)
      }
    }
    .padding(12)
    .card()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("worktree-row-" + (tree.main ? "main" : tree.name))
  }

  @ViewBuilder private func actions(_ tree: WorktreeInfo) -> some View {
    if let id = tree.project {
      if !tree.main, let base = tree.base, (tree.ahead ?? 0) > 0 {
        Button("合并到 \(base)") { merge(tree, id) }
          .buttonStyle(.loom(.primary, small: true))
          .disabled(busy != nil || (tree.changed ?? 0) > 0)
          .help((tree.changed ?? 0) > 0 ? "先提交这里的改动，再合并" : "把 \(tree.branch ?? "") 的提交合并到 \(base)")
          .accessibilityIdentifier("worktree-merge")
      }
      Button("新对话") {
        dismiss()
        workspace.newConversation(in: id)
      }
      .buttonStyle(.loom(small: true)).disabled(tree.missing)
      Menu {
        Button("在 Finder 中显示", systemImage: "folder") { workspace.reveal(tree.path) }
          .disabled(tree.missing)
        if !tree.main {
          Divider()
          Button("移除…", systemImage: "trash", role: .destructive) { removing = tree }
        }
      } label: {
        Image(systemName: "ellipsis")
      }
      .menuStyle(.button).buttonStyle(.icon).menuIndicator(.hidden).fixedSize()
      .disabled(busy != nil)
      .accessibilityLabel("更多操作").accessibilityIdentifier("worktree-more")
    } else if !tree.missing {
      Button("在 Loom 中打开") {
        run(tree) { _ = try $0.openWorktree(project, path: tree.path) }
      }
      .buttonStyle(.loom(small: true)).disabled(busy != nil)
      .accessibilityIdentifier("worktree-open")
    }
  }

  private func removedRow(_ tree: Project) -> some View {
    HStack {
      Text(tree.name).font(Typo.uiMedium).foregroundStyle(Palette.text2)
      let count = workspace.items.filter { $0.project == tree.id }.count
      if count > 0 { Text("\(count) 个对话").font(Typo.caption).foregroundStyle(Palette.text3) }
      Spacer()
      Button("恢复") {
        run(nil) { try $0.restoreWorktree(tree.id) }
      }
      .buttonStyle(.loom(small: true)).disabled(busy != nil)
    }
    .padding(.horizontal, 12).padding(.vertical, 8)
    .card()
  }

  private func summary(_ tree: WorktreeInfo) -> String {
    var parts = [String]()
    if let base = tree.base, let ahead = tree.ahead, let behind = tree.behind {
      parts.append(WorktreeText.commits(base: base, ahead: ahead, behind: behind))
    }
    parts.append((tree.path as NSString).abbreviatingWithTildeInPath)
    return parts.joined(separator: " · ")
  }

  private func consequences(_ tree: WorktreeInfo) -> String {
    var parts = [String]()
    if let changed = tree.changed, changed > 0 { parts.append("\(changed) 个未提交的文件会丢失，无法恢复。") }
    parts.append("对话会保留；保留分支的话，之后可以恢复这个 Worktree。")
    if let ahead = tree.ahead, ahead > 0, let base = tree.base {
      parts.append("分支上有 \(ahead) 个提交还没有合并到 \(base)，删除分支会丢掉它们。")
    }
    return parts.joined(separator: "\n")
  }

  // MARK: Actions

  private func load() async {
    let id = project
    do {
      checkouts = try await workspace.background { try $0.worktrees(id, details: true) }
    } catch { failure = error.localizedDescription }
  }

  private func merge(_ tree: WorktreeInfo, _ id: String) {
    conflict = nil
    run(tree) {
      let result = try $0.mergeWorktree(id)
      await MainActor.run {
        if result.conflicts.isEmpty {
          notice = "已把 \(result.commits) 个提交合并到 \(result.into)。"
        } else {
          conflict = (id, result)
        }
      }
    }
  }

  private func remove(_ tree: WorktreeInfo, deleteBranch: Bool) {
    guard let id = tree.project, let found = workspace.project(id) else { return }
    // Force only what the dialog just told the user about.
    let force = (tree.changed ?? 0) > 0 || (deleteBranch && (tree.ahead ?? 0) > 0) || tree.missing
    busy = tree.path
    Task {
      defer { busy = nil }
      do {
        try await workspace.removeWorktree(found, force: force, deleteBranch: deleteBranch)
        failure = nil
      } catch { failure = error.localizedDescription }
      await load()
    }
  }

  private func run(_ tree: WorktreeInfo?, _ work: @escaping @Sendable (DaemonClient) async throws -> Void) {
    guard let db = workspace.db else { return }
    busy = tree?.path ?? ""
    failure = nil
    notice = nil
    Task {
      defer { busy = nil }
      do {
        try await Task.detached(priority: .userInitiated) { try await work(db) }.value
      } catch { failure = error.localizedDescription }
      workspace.reload()
      workspace.refreshHeads()
      await load()
    }
  }
}
