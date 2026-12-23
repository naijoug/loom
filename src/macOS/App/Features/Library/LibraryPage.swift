import LoomCore
import SwiftUI

/// Product libraries from research: every topic found in the user's projects and Research
/// answers, then one topic's products, features and comparison table.
struct LibraryPage: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: LibraryModel

  var body: some View {
    VStack(spacing: 0) {
      if let info = model.open, let library = model.library {
        LibraryTopicView(workspace: workspace, model: model, info: info, library: library)
      } else {
        home
      }
    }
    .overlay(alignment: .top) {
      if let failure = model.failure {
        NoticeBanner(text: failure) {
          Button { model.failure = nil } label: { Image(systemName: "xmark") }
            .buttonStyle(IconButtonStyle(size: 20)).accessibilityLabel("关闭提示")
        }
        .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.corner))
        .frame(maxWidth: 560).padding(.top, 68).padding(.horizontal, 20)
      }
    }
    .sheet(isPresented: Binding(get: { !model.notes.isEmpty }, set: { if !$0 { model.notes = [] } })) {
      NoteSheet(workspace: workspace, model: model)
    }
    .task(id: workspace.projects.count) { model.refresh(workspace.db) }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      model.refresh(workspace.db)
    }
  }

  // MARK: Topics

  @ViewBuilder private var home: some View {
    PageHeader(workspace: workspace, title: "资料库") {
      Text("调研过的产品、它们的功能，以及每个功能怎样做").font(Typo.caption).foregroundStyle(Palette.text2)
    } actions: {
      HStack(spacing: 6) {
        Button { model.refresh(workspace.db) } label: { Image(systemName: "arrow.clockwise") }
          .buttonStyle(.icon).help("重新查找").accessibilityLabel("重新查找")
        Button { workspace.compareProducts() } label: { Label("对比一类产品", systemImage: "plus") }
          .buttonStyle(.loom(.primary)).accessibilityIdentifier("library-new")
      }
    }
    if let topics = model.topics, !topics.isEmpty {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280, maximum: 420), spacing: 14)], alignment: .leading, spacing: 14) {
          ForEach(topics) { TopicCard(workspace: workspace, model: model, info: $0) }
        }
        .padding(24)
      }
    } else if model.topics == nil && model.failure == nil {
      ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 12) {
        Image(systemName: "books.vertical").font(.system(size: 30)).foregroundStyle(Palette.text3)
        Text("还没有资料库").font(Typo.title)
        Text("让 Agent 对比一类产品，结果会按产品和功能整理在这里。\n项目的 docs 或 research 文件夹里的 *.library.json 也会列出。")
          .font(Typo.ui).foregroundStyle(Palette.text2).multilineTextAlignment(.center)
        Button("对比一类产品") { workspace.compareProducts() }.buttonStyle(.loom()).padding(.top, 6)
      }
      .padding(24)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

/// One topic on the library's first page.
private struct TopicCard: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: LibraryModel
  let info: LibraryInfo
  @State private var hovering = false

  private var origin: String {
    let project = info.project.flatMap { workspace.project($0)?.name }
    return [info.conversation == nil ? project : ["研究", project].compactMap { $0 }.joined(separator: " · "), info.updated]
      .compactMap { $0 }.joined(separator: " · ")
  }

  var body: some View {
    Button { model.show(info, workspace.db) } label: {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
          Image(systemName: info.problem == nil ? "square.grid.3x3.topleft.filled" : "exclamationmark.triangle.fill")
            .foregroundStyle(info.problem == nil ? Palette.accent : Palette.warning)
          Text(info.title).font(Typo.heading).lineLimit(1)
        }
        Text(info.problem ?? info.summary ?? "").font(Typo.ui).foregroundStyle(Palette.text2)
          .lineLimit(3, reservesSpace: true).lineSpacing(2).multilineTextAlignment(.leading)
        HStack(spacing: 6) {
          if info.problem == nil {
            MetaChip(text: "\(info.products) 个产品")
            MetaChip(text: "\(info.features) 个功能")
          }
          Spacer(minLength: 0)
        }
        Text(origin).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .card()
      .overlay {
        RoundedRectangle(cornerRadius: Theme.cardCorner)
          .strokeBorder(hovering && info.problem == nil ? Palette.accent.opacity(0.5) : .clear, lineWidth: 1)
      }
      .contentShape(RoundedRectangle(cornerRadius: Theme.cardCorner))
    }
    .buttonStyle(.plain)
    .disabled(info.problem != nil)
    .onHover { hovering = $0 }
    .help(info.path ?? "")
    .accessibilityIdentifier("library-topic-" + info.title)
  }
}
