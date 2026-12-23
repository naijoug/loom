import LoomCore
import SwiftUI

/// Composer chip that picks where a new conversation works: the project's own folder, or a
/// worktree with its own branch. Hidden for folders that are not git repositories.
struct CheckoutChoice: View {
  @ObservedObject var workspace: Workspace

  var body: some View {
    if workspace.worktreesSupported, let parent = workspace.parentProject(workspace.project),
      workspace.head(parent.id) != nil
    {
      let current = workspace.project(workspace.project)
      let tree = current?.worktree == nil ? nil : current
      ChipPicker(
        label: ControlLabel(
          text: tree?.name ?? workspace.head(parent.id)?.label ?? "当前目录",
          symbol: "arrow.triangle.branch", tint: tree == nil ? nil : Palette.accent),
        id: "composer-checkout",
        help: tree == nil ? "在项目目录的当前分支上工作" : "在 Worktree 里工作：\(tree?.path ?? "")"
      ) { close in
        PickerPanel(
          title: "在哪里工作", footer: "Worktree 是同一仓库的另一份目录，有自己的分支。几个 Agent 可以同时工作，互不影响。",
          width: 340
        ) {
          row(parent, close)
          let trees = workspace.worktrees(of: parent.id)
          PickerList(count: trees.count, visible: 6) {
            ForEach(trees) { tree in row(tree, close) }
          }
          Button {
            close()
            workspace.worktreeDialog = .create(project: parent.id, starts: true)
          } label: {
            Label("新建 Worktree…", systemImage: "plus")
          }
          .buttonStyle(RowButtonStyle())
          .accessibilityIdentifier("checkout-new")
          Button {
            close()
            workspace.worktreeDialog = .manage(project: parent.id)
          } label: {
            Label("管理 Worktree…", systemImage: "slider.horizontal.3")
          }
          .buttonStyle(RowButtonStyle())
          .accessibilityIdentifier("checkout-manage")
        }
      }
    }
  }

  private func row(_ project: Project, _ close: @escaping () -> Void) -> some View {
    let main = project.worktree == nil
    return PickerRow(
      title: main ? "项目目录" : project.name, detail: workspace.head(project.id)?.label ?? "未知分支",
      selected: workspace.project == project.id, id: "checkout-option-" + (main ? "main" : project.name)
    ) {
      workspace.chooseProject(project.id)
      close()
    } icon: {
      PickerSymbol(
        name: main ? "folder" : "arrow.triangle.branch", tint: main ? Palette.text2 : Palette.accent)
    }
  }
}
