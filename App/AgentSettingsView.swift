import AppKit
import LoomCore
import SwiftUI

struct AgentSettingsView: View {
  @ObservedObject var workspace: Workspace

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("本机 Agent").font(.title2.bold())
        Spacer()
        Button {
          workspace.hydrateEnvironment(refresh: true)
        } label: {
          Label("重新检测", systemImage: "arrow.clockwise")
        }
      }
      Text("打开开关，即可在 Chat 和 Research 中使用。").foregroundStyle(.secondary)
      if let warning = workspace.environmentWarning {
        Text(warning).font(.caption).foregroundStyle(.secondary)
      }
      ForEach(workspace.localAgents) { settings in
        Divider()
        LocalAgentRow(workspace: workspace, settings: settings)
      }
    }.padding(22).frame(width: 540)
      .onAppear { workspace.refreshAgents() }
  }
}

private struct LocalAgentRow: View {
  @ObservedObject var workspace: Workspace
  let settings: LocalAgentSettings
  @State private var feedback = ""
  @State private var checking = false
  @State private var editingModel = false
  @State private var confirmProbe = false

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text(settings.agent.name).font(.headline)
        Text(feedback.isEmpty ? status : feedback).font(.caption).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
      }
      Spacer()
      if settings.resolvedPath == nil {
        Button("选择程序…") {
          let panel = NSOpenPanel()
          panel.canChooseDirectories = false
          panel.showsHiddenFiles = true
          if panel.runModal() == .OK, let url = panel.url {
            save(enabled: true, path: url.path, model: settings.model)
          }
        }
      } else {
        Menu {
          Button("测试连接") { checkConnection() }.disabled(!settings.available || checking)
          Button("测试模型…") { confirmProbe = true }.disabled(!settings.available || checking)
          Button("默认模型…") { editingModel = true }
          if settings.path != nil {
            Button("恢复自动检测") { save(enabled: settings.enabled, path: nil, model: settings.model) }
          }
        } label: {
          Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton).fixedSize().accessibilityLabel(settings.agent.name + " 选项")
      }
      Toggle(
        "启用 " + settings.agent.name,
        isOn: Binding(
          get: { settings.available },
          set: { save(enabled: $0, path: settings.path, model: settings.model) }
        )
      ).toggleStyle(.switch).labelsHidden().disabled(settings.resolvedPath == nil)
        .accessibilityIdentifier("enable-" + settings.agent.rawValue)
    }
    .confirmationDialog("向当前模型发送一个最小只读请求？这会使用账户额度。", isPresented: $confirmProbe) {
      Button("测试模型") { checkConnection(live: true) }
    }
    .sheet(isPresented: $editingModel) {
      AgentModelView(settings: settings) { model in
        save(enabled: settings.enabled, path: settings.path, model: model)
      }
    }
  }
  private var status: String {
    if settings.resolvedPath == nil { return "未检测到" }
    if !settings.enabled { return "已安装 · 已停用" }
    return settings.model.map { "已启用 · " + $0 } ?? "已启用 · 跟随 Agent 默认模型"
  }
  @discardableResult private func save(enabled: Bool, path: String?, model: String?) -> Bool {
    do {
      guard let db = workspace.db else { throw LoomError("资料库不可用。") }
      try db.saveAgent(settings.agent, enabled: enabled, path: path, model: model)
      feedback = ""
      workspace.refreshAgents()
      workspace.hydrateEnvironment(refresh: true)
      return true
    } catch {
      feedback = error.localizedDescription
      return false
    }
  }
  private func checkConnection(live: Bool = false) {
    checking = true
    feedback = live ? "正在验证模型…" : "正在检测连接…"
    let agent = settings.agent
    Task {
      let config: LocalAgentSettings
      do { config = try await workspace.readySettings(agent) } catch {
        feedback = error.localizedDescription
        checking = false
        return
      }
      if live {
        do {
          let name = try await Task.detached { try config.testModel() }.value
          feedback = "模型已响应 · " + name
        } catch { feedback = error.localizedDescription }
      } else {
        let report = await Task.detached { config.diagnostics() }.value
        let labels = [
          "logged-in": "CLI 已登录", "not-logged-in": "CLI 未登录", "custom-provider": "使用自定义网关",
          "unverified": "登录状态未确认",
        ]
        feedback =
          report["error"]
          ?? ("协议正常 · " + (labels[report["authentication"] ?? ""] ?? "登录状态未确认") + " · 模型待验证")
      }
      checking = false
    }
  }
}

private struct AgentModelView: View {
  let settings: LocalAgentSettings
  let save: (String) -> Bool
  @Environment(\.dismiss) private var dismiss
  @State private var model: String
  @State private var models = [String]()
  @State private var search = ""
  @State private var status = ""
  init(settings: LocalAgentSettings, save: @escaping (String) -> Bool) {
    self.settings = settings
    self.save = save
    _model = State(initialValue: settings.model ?? "")
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(settings.agent.name + " 默认模型").font(.headline)
      TextField("留空以使用 Agent 自己的默认模型", text: $model)
      if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
      if settings.agent == .opencode && settings.available {
        if !models.isEmpty {
          TextField("搜索本机模型", text: $search)
          List(
            models.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) },
            id: \.self
          ) { name in
            Button(name) { model = name }.buttonStyle(.plain)
          }.frame(height: 190)
        }
      }
      HStack {
        Spacer()
        Button("取消") { dismiss() }
        Button("保存") { if save(model) { dismiss() } else { status = "无法保存，请检查模型名称。" } }
          .keyboardShortcut(.defaultAction)
      }
    }.padding(18).frame(width: 440)
      .task {
        guard settings.agent == .opencode && settings.available else { return }
        status = "正在读取本机模型…"
        do {
          let snapshot = settings
          models = try await Task.detached { try snapshot.openCodeModels() }.value
          status = models.isEmpty ? "OpenCode 没有列出可用模型。" : ""
        } catch { status = error.localizedDescription }
      }
  }
}
