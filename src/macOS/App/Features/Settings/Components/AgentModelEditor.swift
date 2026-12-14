import AppKit
import LoomCore
import SwiftUI

/// Sheet for choosing an agent's default model.

struct AgentModelEditor: View {
  let settings: LocalAgentSettings
  let db: DaemonClient?
  let save: (String) -> Bool
  let close: () -> Void
  @State private var model: String
  @State private var models = [String]()
  @State private var search = ""
  @State private var status = ""
  init(
    settings: LocalAgentSettings, db: DaemonClient?, save: @escaping (String) -> Bool,
    close: @escaping () -> Void
  ) {
    self.settings = settings
    self.db = db
    self.save = save
    self.close = close
    _model = State(initialValue: settings.model ?? "")
  }
  private var listsModels: Bool {
    settings.available
      && (settings.acp != nil || [.opencode, .codex, .claude].contains(settings.agent))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      SectionLabel(text: "默认模型")
      TextField("留空以使用 Agent 自己的默认模型", text: $model)
        .textFieldStyle(.loomMono)
      if !status.isEmpty { Text(status).font(Typo.caption).foregroundStyle(Palette.text2) }
      if listsModels && !models.isEmpty {
        SearchField(text: $search, prompt: "搜索本机模型")
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 1) {
            ForEach(
              models.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) },
              id: \.self
            ) { name in
              Button {
                model = name
              } label: {
                HStack {
                  Text(name).font(Typo.mono).foregroundStyle(Palette.text)
                  Spacer()
                  if name == model { Image(systemName: "checkmark").foregroundStyle(Palette.accent) }
                }
              }
              .buttonStyle(RowButtonStyle(selected: name == model))
            }
          }
          .padding(4)
        }
        .frame(height: 180)
        .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.line, lineWidth: 1))
      }
      HStack {
        Spacer()
        Button("取消") { close() }.buttonStyle(.loom(.ghost, small: true))
        Button("保存") {
          if save(model) { close() } else { status = "无法保存，请检查模型名称。" }
        }
        .buttonStyle(.loom(.primary, small: true))
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(14)
    .background(Palette.canvas, in: RoundedRectangle(cornerRadius: Theme.cardCorner - 2))
    .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner - 2).strokeBorder(Palette.line, lineWidth: 1))
    .task {
      guard listsModels else { return }
      status = "正在读取本机模型…"
      do {
        guard let db else { return }
        let agent = settings.agent
        models = try await Task.detached { try db.models(agent) }.value
        status = models.isEmpty ? "此 Agent 没有列出可用模型。" : ""
      } catch { status = error.localizedDescription }
    }
  }
}
