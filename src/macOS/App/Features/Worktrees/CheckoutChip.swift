import LoomCore
import SwiftUI

/// Where a conversation works, in its header: "⑂ worktree │ branch" in colour for a worktree,
/// a quiet "⑂ branch" for the project's own folder. Opens the checkout's state and actions.
struct CheckoutChip: View {
  @ObservedObject var workspace: Workspace
  let project: String?
  @State private var open = false

  var body: some View {
    if let found = workspace.project(project), found.worktree != nil || workspace.head(project) != nil {
      Button { if workspace.worktreesSupported { open = true } } label: {
        CheckoutLabel(
          name: found.worktree == nil ? nil : found.name,
          branch: found.worktree?.removed == true ? "已移除" : workspace.head(project)?.label)
      }
      .buttonStyle(.plain)
      .layoutPriority(1)
      .help(found.worktree == nil ? "项目目录所在的分支" : "Worktree 和它所在的分支")
      .accessibilityLabel(
        [found.worktree == nil ? nil : "Worktree \(found.name)", workspace.head(project).map { "分支 \($0.label)" }]
          .compactMap { $0 }.joined(separator: "，"))
      .accessibilityIdentifier("checkout-chip")
      .popover(isPresented: $open, arrowEdge: .bottom) {
        CheckoutPanel(workspace: workspace, project: found) { open = false }
      }
    }
  }
}

/// The mark itself, shared by the header and the manager.
struct CheckoutLabel: View {
  let name: String?
  let branch: String?
  var symbol = "arrow.triangle.branch"
  var body: some View {
    let tint = name == nil ? Palette.text2 : Palette.accent
    HStack(spacing: 5) {
      Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold))
      if let name {
        Text(name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
        if branch != nil { Rectangle().fill(tint.opacity(0.35)).frame(width: 1, height: 10) }
      }
      if let branch {
        Text(branch).lineLimit(1).truncationMode(.middle)
          .foregroundStyle(name == nil ? tint : Palette.text2)
      }
    }
    .font(Typo.caption)
    .foregroundStyle(tint)
    .padding(.horizontal, 7)
    .frame(height: 20)
    .background(tint.opacity(name == nil ? 0.08 : 0.12), in: RoundedRectangle(cornerRadius: 5))
    .contentShape(RoundedRectangle(cornerRadius: 5))
  }
}

/// State and actions of one checkout.
private struct CheckoutPanel: View {
  @ObservedObject var workspace: Workspace
  let project: Project
  let close: () -> Void
  @State private var info: WorktreeInfo?
  @State private var failure: String?

  var body: some View {
    let parent = workspace.parentProject(project.id) ?? project
    PickerPanel(title: project.worktree == nil ? "项目目录" : "Worktree", width: 340) {
      VStack(alignment: .leading, spacing: 7) {
        if project.worktree != nil { line("名称", project.name) }
        line("分支", workspace.head(project.id)?.label ?? "—")
        line("改动", info?.changed.map { $0 == 0 ? "没有未提交的改动" : "\($0) 个文件未提交" } ?? "…")
        if let info, let base = info.base, let ahead = info.ahead, let behind = info.behind {
          line("提交", WorktreeText.commits(base: base, ahead: ahead, behind: behind))
        }
        line("目录", (project.path as NSString).abbreviatingWithTildeInPath)
        if let failure {
          Text(failure).font(Typo.caption).foregroundStyle(Palette.danger)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(.horizontal, 8).padding(.bottom, 8)
      action("在 Finder 中显示", "folder") { workspace.reveal(project.path) }
      action("在这里打开终端", "terminal") {
        workspace.terminal = nil
        workspace.page = .terminals
      }
      if project.worktree == nil {
        action("新建 Worktree…", "plus") {
          workspace.worktreeDialog = .create(project: parent.id, starts: true)
        }
      }
      action(
        project.worktree == nil ? "管理 Worktree…" : "合并、移除或管理…", "slider.horizontal.3",
        id: "checkout-panel-manage"
      ) { workspace.worktreeDialog = .manage(project: parent.id) }
    }
    .task {
      do {
        let id = project.id
        info = try await workspace.background { try $0.worktrees(id, details: true) }
          .first { $0.project == id }
      } catch { failure = error.localizedDescription }
    }
  }

  private func line(_ label: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Text(label).foregroundStyle(Palette.text3).frame(width: 30, alignment: .leading)
      Text(value).foregroundStyle(Palette.text).textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }
    .font(Typo.caption)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func action(
    _ title: String, _ symbol: String, id: String = "", _ run: @escaping () -> Void
  ) -> some View {
    Button {
      close()
      run()
    } label: {
      HStack(spacing: 9) {
        Image(systemName: symbol).font(.system(size: 11, weight: .medium))
          .foregroundStyle(Palette.text2).frame(width: 16)
        Text(title)
      }
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityIdentifier(id)
  }
}

enum WorktreeText {
  static func commits(base: String, ahead: Int, behind: Int) -> String {
    switch (ahead, behind) {
    case (0, 0): "和 \(base) 一致"
    case (_, 0): "比 \(base) 多 \(ahead) 个提交"
    case (0, _): "比 \(base) 少 \(behind) 个提交"
    default: "比 \(base) 多 \(ahead) 个、少 \(behind) 个提交"
    }
  }
}
