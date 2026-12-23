import AppKit
import LoomCore
import SwiftUI

/// The project's plan documents: a list beside the open one, which can be handed to an Agent or
/// turned into tasks.
struct PlanDocuments: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: PlanModel
  let project: String?

  var body: some View {
    Group {
      if let documents = model.documents, !documents.isEmpty || model.reading != nil {
        GeometryReader { geo in
          HStack(spacing: 0) {
            list(documents).frame(width: min(300, max(220, geo.size.width * 0.34)))
            Rectangle().fill(Palette.line).frame(width: 1)
            reader.frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
      } else if model.loading {
        ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        empty
      }
    }
    .task(id: project) { model.refresh(project, workspace.db) }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      model.refresh(project, workspace.db)
    }
  }

  private var empty: some View {
    VStack(spacing: 10) {
      Image(systemName: "doc.text").font(.system(size: 28)).foregroundStyle(Palette.text3)
      Text(project == nil ? "还没有项目" : "这个项目还没有计划文档").font(Typo.heading)
      Text("Loom 会读取项目里 docs/plans、plans 文件夹中的 Markdown，以及 TODO.md 和 ROADMAP.md。")
        .font(Typo.ui).foregroundStyle(Palette.text2).multilineTextAlignment(.center)
      if let project {
        Button("让 Agent 写一份计划") {
          workspace.newConversation(in: project)
          workspace.insertDraft("先读代码，再写一份计划到 docs/plans/，说明目标、步骤和验收方式，步骤用 - [ ] 列出，先不要改代码。\n\n目标：", append: true)
        }
        .buttonStyle(.loom()).padding(.top, 6).accessibilityIdentifier("plan-write")
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func list(_ documents: [PlanDocument]) -> some View {
    ScrollView {
      LazyVStack(spacing: 1) {
        ForEach(documents) { document in
          Button { if let project { model.read(document.path, in: project, workspace.db) } } label: {
            VStack(alignment: .leading, spacing: 3) {
              Text(document.title).font(Typo.uiMedium).lineLimit(2).multilineTextAlignment(.leading)
              HStack(spacing: 6) {
                Text(Self.folder(document.path)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                if document.total > 0 { Text("\(document.done)/\(document.total)").monospacedDigit() }
              }
              .font(Typo.caption).foregroundStyle(Palette.text3)
            }
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .buttonStyle(RowButtonStyle(selected: model.reading?.path == document.path))
          .help(document.path)
          .accessibilityIdentifier("plan-document")
        }
      }
      .padding(8)
    }
  }

  /// "2026-12-23/09:53-loop.md" without the plan folder every document shares.
  static func place(_ path: String) -> String {
    for folder in ["docs/plans/", "docs/plan/", "plans/", "plan/"] where path.hasPrefix(folder) {
      return String(path.dropFirst(folder.count))
    }
    return path
  }

  /// The dated folder a plan is in; a file outside one shows its own name.
  static func folder(_ path: String) -> String {
    let place = place(path), folder = (place as NSString).deletingLastPathComponent
    return folder.isEmpty ? place : folder
  }

  @ViewBuilder private var reader: some View {
    if let reading = model.reading {
      let title = model.documents?.first { $0.path == reading.path }?.title
        ?? ((reading.path as NSString).lastPathComponent as NSString).deletingPathExtension
      let source = workspace.documentSource(reading.project, reading.path)
      let open = PlanDocument.openItems(reading.text)
      VStack(spacing: 0) {
        HStack(spacing: 8) {
          if model.trail.count > 1 {
            Button { model.back() } label: { Image(systemName: "chevron.left") }
              .buttonStyle(IconButtonStyle(size: 24)).help("返回上一篇").accessibilityLabel("返回上一篇")
          }
          Text(Self.place(reading.path)).font(Typo.caption).foregroundStyle(Palette.text2)
            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
          Spacer(minLength: 8)
          if let task = workspace.tasks.first(where: { $0.source == source }) {
            Button("已在计划中") { workspace.showTask(task.id) }.buttonStyle(.loom(small: true)).fixedSize()
          } else {
            Button("加入任务") {
              workspace.addTask(
                title, note: "按计划 @\(reading.path) 实现，完成后更新这份计划。", project: reading.project, source: source,
                sourceTitle: (reading.path as NSString).lastPathComponent)
            }
            .buttonStyle(.loom(small: true)).fixedSize().accessibilityIdentifier("plan-add")
          }
          Button("交给 Agent") { workspace.startDocument(reading.path, title: title, in: reading.project) }
            .buttonStyle(.loom(.primary, small: true)).fixedSize().accessibilityIdentifier("plan-run")
          Menu {
            if !open.isEmpty {
              Button("把 \(open.count) 个未完成项各建一个任务") { add(open, reading) }
              Divider()
            }
            Button("在 Finder 中显示") { reveal(reading.path, reading.project) }
          } label: { Image(systemName: "ellipsis") }
            .menuStyle(.button).buttonStyle(IconButtonStyle(size: 24)).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("管理计划文档").accessibilityIdentifier("plan-menu")
        }
        .padding(.leading, 16).padding(.trailing, 10)
        .frame(height: 42)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        DocumentView(text: reading.text) { url in
          guard let path = model.target(of: url) else { return NSSound.beep() }
          if path.lowercased().hasSuffix(".md") {
            model.read(path, in: reading.project, following: true, workspace.db)
          } else {
            reveal(path, reading.project)
          }
        }
        .id(reading.project + reading.path)
      }
    }
  }

  /// Skips the ones an earlier import already made.
  private func add(_ items: [String], _ reading: PlanModel.Reading) {
    let source = workspace.documentSource(reading.project, reading.path)
    let known = Set(workspace.tasks.filter { $0.source == source }.map(\.title))
    for item in items where !known.contains(item) {
      workspace.addTask(
        String(item.prefix(200)), note: "来自计划 @\(reading.path)", project: reading.project, source: source,
        sourceTitle: (reading.path as NSString).lastPathComponent)
    }
    model.tab = .tasks
  }

  private func reveal(_ path: String, _ project: String) {
    guard let root = workspace.project(project)?.path else { return }
    let url = URL(fileURLWithPath: root).appendingPathComponent(path)
    guard FileManager.default.fileExists(atPath: url.path) else { return NSSound.beep() }
    NSWorkspace.shared.activateFileViewerSelecting([url])
  }
}
