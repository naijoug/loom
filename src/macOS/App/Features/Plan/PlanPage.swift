import LoomCore
import SwiftUI

/// Planning: the user's tasks across projects, and the plan documents kept in a project.
struct PlanPage: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: PlanModel

  /// Documents belong to one project, so "all projects" falls back to the current one.
  private var documentProject: String? {
    model.project ?? workspace.parentProject(workspace.project)?.id ?? workspace.parentProjects.first?.id
  }

  var body: some View {
    VStack(spacing: 0) {
      PageHeader(workspace: workspace, title: "计划") {
        Text(summary).font(Typo.caption).foregroundStyle(Palette.text2)
      } actions: {
        if model.tab == .documents {
          Button { model.refresh(documentProject, workspace.db) } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(.icon).help("重新读取").accessibilityLabel("重新读取")
        }
      }
      toolbar
      switch model.tab {
      case .tasks: TaskList(workspace: workspace, model: model)
      case .documents: PlanDocuments(workspace: workspace, model: model, project: documentProject)
      }
    }
    .overlay(alignment: .bottom) {
      if let failure = model.failure {
        NoticeBanner(text: failure) {
          Button { model.failure = nil } label: { Image(systemName: "xmark") }
            .buttonStyle(IconButtonStyle(size: 20)).accessibilityLabel("关闭提示")
        }
        .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.corner))
        .frame(maxWidth: 560).padding(20)
      }
    }
  }

  private var summary: String {
    let tasks = workspace.tasks
    let parts = [PlanTask.Stage.review, .doing, .todo].compactMap { stage -> String? in
      let count = tasks.filter { $0.stage == stage }.count
      return count == 0 ? nil : "\(count) 个\(stage.title)"
    }
    return parts.isEmpty ? "记下要做的事，再交给 Agent" : parts.joined(separator: " · ")
  }

  private var toolbar: some View {
    HStack(spacing: 10) {
      Picker("", selection: $model.tab) {
        ForEach(PlanModel.Tab.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      .pickerStyle(.segmented).labelsHidden().fixedSize()
      .accessibilityIdentifier("plan-tab")
      Spacer(minLength: 0)
      let shown = model.tab == .documents ? documentProject : model.project
      Menu {
        if model.tab == .tasks {
          option("全部项目", nil, shown)
          Divider()
        }
        ForEach(workspace.parentProjects) { option($0.name, $0.id, shown) }
      } label: { Label(workspace.project(shown)?.name ?? "全部项目", systemImage: "folder") }
        .menuStyle(.button).buttonStyle(.loom(small: true)).fixedSize()
        .accessibilityIdentifier("plan-project")
    }
    .padding(.horizontal, 16)
    .frame(height: 46)
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
  }

  private func option(_ name: String, _ id: String?, _ shown: String?) -> some View {
    Button { model.project = id } label: {
      if shown == id { Label(name, systemImage: "checkmark") } else { Text(name) }
    }
  }
}
