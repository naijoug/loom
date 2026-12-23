import LoomCore
import SwiftUI

/// Creates a worktree: a name, and a new branch from a starting point or an existing branch.
/// Everything is filled in, so Return is enough.
struct NewWorktreeSheet: View {
  @ObservedObject var workspace: Workspace
  let project: String
  let starts: Bool
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var branch = ""
  /// Until edited, the branch follows the name.
  @State private var branchEdited = false
  @State private var existing = false
  @State private var base = ""
  @State private var chosen = ""
  @State private var branches = [String]()
  @State private var checkouts = [WorktreeInfo]()
  @State private var working = false
  @State private var failure: String?
  @FocusState private var naming: Bool

  /// Branches no checkout is using.
  private var free: [String] {
    let used = Set(checkouts.compactMap(\.branch))
    return branches.filter { !used.contains($0) }
  }
  private var slug: String {
    name.trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).joined(separator: "-")
  }
  private var newBranch: String { branchEdited ? branch : slug.isEmpty ? "" : "loom/" + slug }
  private var ready: Bool {
    !working && !slug.isEmpty && (existing ? !chosen.isEmpty : !newBranch.isEmpty)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text("新建 Worktree").font(Typo.heading)
        Text("\(workspace.project(project)?.name ?? "项目") 的另一份目录，有自己的分支。在里面的改动不影响项目目录，完成后可以合并回来。")
          .font(Typo.caption).foregroundStyle(Palette.text2)
          .fixedSize(horizontal: false, vertical: true)
      }
      Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 12) {
        row("名称") {
          TextField("例如 login-fix", text: $name).textFieldStyle(.loom).focused($naming)
            .onSubmit(create).accessibilityIdentifier("worktree-name")
        }
        row("分支") {
          Picker("分支", selection: $existing) {
            Text("新分支").tag(false)
            Text("已有分支").tag(true)
          }
          .pickerStyle(.segmented).labelsHidden().fixedSize()
          .disabled(free.isEmpty)
          .accessibilityIdentifier("worktree-branch-kind")
        }
        if existing {
          row("") {
            Picker("已有分支", selection: $chosen) { ForEach(free, id: \.self) { Text($0).tag($0) } }
              .labelsHidden().accessibilityIdentifier("worktree-existing")
          }
        } else {
          row("") {
            TextField(
              "分支名",
              text: Binding(get: { newBranch }, set: { branch = $0; branchEdited = true })
            )
            .textFieldStyle(.loomMono).onSubmit(create).accessibilityIdentifier("worktree-branch")
          }
          row("起点") {
            Picker("起点", selection: $base) { ForEach(branches, id: \.self) { Text($0).tag($0) } }
              .labelsHidden().accessibilityIdentifier("worktree-base")
          }
        }
      }
      if let changed = checkouts.first?.changed, changed > 0 {
        Label("项目目录里有 \(changed) 个文件未提交，它们不会带到新的 Worktree。", systemImage: "info.circle")
          .font(Typo.caption).foregroundStyle(Palette.warning)
      }
      if let failure {
        Text(failure).font(Typo.caption).foregroundStyle(Palette.danger).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("worktree-error")
      }
      HStack {
        if working {
          ProgressView().controlSize(.small)
          Text("正在检出文件…").font(Typo.caption).foregroundStyle(Palette.text2)
        }
        Spacer()
        Button("取消") { dismiss() }.buttonStyle(.loom()).keyboardShortcut(.cancelAction)
          .disabled(working)
        Button(starts ? "新建并开始" : "新建", action: create)
          .buttonStyle(.loom(.primary)).keyboardShortcut(.defaultAction).disabled(!ready)
          .accessibilityIdentifier("worktree-create")
      }
    }
    .padding(20)
    .frame(width: 460)
    .background(Palette.surface)
    .interactiveDismissDisabled(working)
    .task { await load() }
  }

  private func row<Field: View>(_ label: String, @ViewBuilder _ field: () -> Field) -> some View {
    GridRow {
      Text(label).font(Typo.ui).foregroundStyle(Palette.text2)
      field().frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func load() async {
    let id = project
    let taken = Set(workspace.projects.compactMap { $0.worktree?.name })
    name = WorktreeNames.suggest(avoiding: taken)
    naming = true
    do {
      (branches, checkouts) = try await workspace.background {
        (try $0.branches(id), try $0.worktrees(id, details: true))
      }
      base = checkouts.first?.branch ?? branches.first ?? ""
      chosen = free.first ?? ""
    } catch { failure = error.localizedDescription }
  }

  private func create() {
    guard ready else { return }
    working = true
    failure = nil
    let id = project, slug = slug
    let wanted: WorktreeBranch = existing
      ? .existing(chosen) : .new(newBranch, base: base.isEmpty ? nil : base)
    Task {
      defer { working = false }
      do {
        let made = try await workspace.background {
          try $0.createWorktree(id, name: slug, branch: wanted)
        }
        workspace.reload()
        workspace.refreshHeads()
        dismiss()
        guard starts else { return }
        if workspace.selected == nil && workspace.page == .conversations {
          workspace.chooseProject(made.id)
          workspace.focusRequest += 1
        } else {
          workspace.newConversation(in: made.id)
        }
      } catch { failure = error.localizedDescription }
    }
  }
}
