import LoomCore
import SwiftUI

/// Tasks grouped by stage, what waits for the user first, with a field that adds one.
struct TaskList: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: PlanModel
  @State private var title = ""
  @FocusState private var adding: Bool

  private var target: String? { model.project ?? workspace.parentProject(workspace.project)?.id }

  var body: some View {
    let tasks = workspace.tasks.filter { model.project == nil || $0.project == model.project }
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          addField
          if tasks.isEmpty { empty }
          ForEach([PlanTask.Stage.review, .doing, .todo], id: \.self) { stage in
            group(stage, tasks.filter { $0.stage == stage })
          }
          done(tasks.filter { $0.stage == .done }.sorted { $0.updated > $1.updated })
        }
        .padding(.horizontal, 24).padding(.vertical, 18)
        .frame(maxWidth: 800)
        .frame(maxWidth: .infinity)
      }
      .onAppear {
        if let id = model.open { proxy.scrollTo(id, anchor: .center) } else { adding = true }
      }
    }
  }

  private var addField: some View {
    HStack(spacing: 10) {
      Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.accent)
      TextField("添加任务，按回车保存", text: $title)
        .textFieldStyle(.plain).font(Typo.body)
        .focused($adding)
        .onSubmit(add)
        .accessibilityIdentifier("task-add")
      if let name = workspace.project(target)?.name { MetaChip(text: name, symbol: "folder") }
    }
    .padding(.horizontal, 14)
    .frame(height: 42)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner)
        .strokeBorder(adding ? Palette.accent.opacity(0.6) : Palette.line, lineWidth: 1))
  }

  private func add() {
    guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    if workspace.addTask(title, project: target) != nil { title = "" }
    adding = true
  }

  private var empty: some View {
    VStack(spacing: 10) {
      Image(systemName: "checklist").font(.system(size: 28)).foregroundStyle(Palette.text3)
      Text("还没有任务").font(Typo.heading)
      Text("任务会跟着对话走：开始后是「进行中」，Agent 做完变成「待检查」，由你确认完成。\n资料库里的功能和项目的计划文档也可以加进来。")
        .font(Typo.ui).foregroundStyle(Palette.text2).multilineTextAlignment(.center).lineSpacing(3)
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 56)
  }

  @ViewBuilder private func group(_ stage: PlanTask.Stage, _ tasks: [PlanTask]) -> some View {
    if !tasks.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        SectionLabel(text: "\(stage.title) · \(tasks.count)")
        rows(tasks)
      }
    }
  }

  @ViewBuilder private func done(_ tasks: [PlanTask]) -> some View {
    if !tasks.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Button { withAnimation(.snappy(duration: 0.2)) { model.showsDone.toggle() } } label: {
          HStack(spacing: 5) {
            SectionLabel(text: "完成 · \(tasks.count)")
            Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.text3)
              .rotationEffect(.degrees(model.showsDone ? 90 : 0))
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("task-done-toggle")
        if model.showsDone { rows(Array(tasks.prefix(100))) }
      }
    }
  }

  private func rows(_ tasks: [PlanTask]) -> some View {
    VStack(spacing: 0) {
      ForEach(tasks) { task in
        if task.id != tasks.first?.id { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 42) }
        TaskRow(workspace: workspace, model: model, task: task).id(task.id)
      }
    }
    .card()
  }
}
