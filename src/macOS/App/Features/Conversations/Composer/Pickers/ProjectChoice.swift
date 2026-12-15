import LoomCore
import SwiftUI

/// Composer chip that picks the project a new conversation runs in.

struct ProjectChoice: View {
  @ObservedObject var workspace: Workspace

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: workspace.projectName ?? (workspace.kind == .research ? "无项目" : "选择项目"),
        symbol: "folder"),
      id: "composer-project", help: "项目"
    ) { close in
      PickerPanel(title: "项目", footer: "Agent 在所选项目文件夹中工作。", width: 320) {
        if workspace.kind == .research {
          PickerRow(
            title: "无项目", detail: "只回答问题，不读取任何文件夹。",
            selected: workspace.project == nil, id: "project-option-none"
          ) {
            workspace.project = nil
            close()
          } icon: {
            PickerSymbol(name: "circle.dashed")
          }
        }
        PickerList(count: workspace.projects.count, visible: 6) {
            // Bot workspaces are not projects to pick.
            ForEach(workspace.projects.filter { !workspace.botProjectPaths.contains($0.path) }) { project in
              PickerRow(
                title: project.name,
                detail: (project.path as NSString).abbreviatingWithTildeInPath,
                selected: workspace.project == project.id, id: "project-option-\(project.name)"
              ) {
                workspace.project = project.id
                close()
              } icon: {
                PickerSymbol(name: "folder")
              }
            }
        }
        Button {
          close()
          workspace.addProject()
        } label: {
          Label("打开项目文件夹…", systemImage: "plus")
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityIdentifier("project-add")
      }
    }
  }
}

// MARK: - Agent
