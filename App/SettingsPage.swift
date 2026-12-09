import AppKit
import LoomCore
import SwiftUI

/// Agent settings as a page of the main window. Editors and confirmations open
/// inline in the row they belong to.
struct SettingsPage: View {
  @ObservedObject var workspace: Workspace
  @State private var addingACP = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack(alignment: .firstTextBaseline) {
          VStack(alignment: .leading, spacing: 4) {
            Text("本机 Agent").font(.title2.weight(.semibold))
            Text("打开开关即可在 Chat、Research 和终端中使用。桌面与命令行共享这些设置。")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          Spacer(minLength: 12)
          Button {
            workspace.hydrateEnvironment(refresh: true)
          } label: {
            Label("重新检测", systemImage: "arrow.clockwise")
          }
          Button {
            withAnimation(.snappy(duration: 0.2)) { addingACP = true }
          } label: {
            Label("添加 ACP Agent", systemImage: "plus")
          }
          .buttonStyle(.borderedProminent)
          .disabled(addingACP)
          .accessibilityIdentifier("add-acp")
        }
        if let warning = workspace.environmentWarning {
          NoticeBanner(text: warning, symbol: "info.circle.fill", tint: .blue)
        }
        if addingACP {
          ACPRegistrationCard(workspace: workspace) {
            withAnimation(.snappy(duration: 0.2)) { addingACP = false }
          }
        }
        VStack(spacing: 0) {
          ForEach(Array(workspace.localAgents.enumerated()), id: \.element.id) { index, settings in
            if index > 0 { Divider().padding(.leading, 60) }
            LocalAgentRow(workspace: workspace, settings: settings)
          }
          if workspace.localAgents.isEmpty {
            HStack(spacing: 8) {
              ProgressView().controlSize(.small)
              Text("正在检测本机 Agent…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
          }
        }
        .modifier(Card())
        Label("排查启动问题时，可在终端运行 loom agent list 查看实际解析结果。", systemImage: "lightbulb")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: 760)
      .padding(28)
      .frame(maxWidth: .infinity)
    }
    .onAppear { workspace.refreshAgents() }
  }
}

struct Card: ViewModifier {
  func body(content: Content) -> some View {
    content
      .background(
        Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Theme.cardCorner)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Theme.hairline, lineWidth: 1))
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
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        AgentAvatar(agent: settings.agent, size: 34)
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(settings.agent.name).font(.headline)
            StateTag(settings: settings)
          }
          Text(summary).font(.caption).foregroundStyle(.secondary)
          if let path = settings.resolvedPath {
            Text(path)
              .font(.system(.caption2, design: .monospaced))
              .foregroundStyle(.tertiary)
              .lineLimit(1)
              .truncationMode(.middle)
              .textSelection(.enabled)
          }
        }
        Spacer(minLength: 8)
        if checking { ProgressView().controlSize(.small) }
        if settings.resolvedPath == nil {
          Button("选择程序…") { chooseProgram() }
        } else {
          Menu {
            Button("测试连接") { checkConnection() }.disabled(!settings.available || checking)
            Button("测试模型…") { confirmProbe = true }.disabled(
              !settings.available || checking || settings.agent.isCustomACP)
            if settings.agent == .opencode {
              Menu("执行协议") {
                ForEach(["acp", "run"], id: \.self) { backend in
                  Button {
                    do {
                      try workspace.db?.openCodeBackend(backend)
                      feedback = ""
                      workspace.refreshAgents()
                    } catch { feedback = error.localizedDescription }
                  } label: {
                    if (settings.acp != nil) == (backend == "acp") {
                      Label(backend, systemImage: "checkmark")
                    } else {
                      Text(backend)
                    }
                  }
                }
              }
            }
            Button("默认模型…") { editingModel = true }
            Divider()
            Button("选择程序…") { chooseProgram() }
            if settings.path != nil {
              Button("恢复自动检测") { save(enabled: settings.enabled, path: nil, model: settings.model) }
            }
          } label: {
            Image(systemName: "ellipsis")
              .frame(width: 26, height: 22)
              .contentShape(Rectangle())
          }
          .menuStyle(.borderlessButton)
          .menuIndicator(.hidden)
          .fixedSize()
          .accessibilityLabel(settings.agent.name + " 选项")
          .accessibilityIdentifier("options-" + settings.agent.rawValue)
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
      if !feedback.isEmpty {
        Text(feedback)
          .font(.callout)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Theme.fill, in: RoundedRectangle(cornerRadius: 8))
          .padding(.leading, 46)
      }
      if confirmProbe {
        HStack(spacing: 10) {
          Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
          Text("向当前模型发送一个最小只读请求？这会使用账户额度。").font(.callout)
          Spacer(minLength: 8)
          Button("取消") { confirmProbe = false }
          Button("测试模型") {
            confirmProbe = false
            checkConnection(live: true)
          }.buttonStyle(.borderedProminent)
        }
        .padding(10)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .padding(.leading, 46)
      }
      if editingModel {
        AgentModelEditor(settings: settings, db: workspace.db) { model in
          save(enabled: settings.enabled, path: settings.path, model: model)
        } close: {
          editingModel = false
        }
        .padding(.leading, 46)
      }
    }
    .padding(14)
    .animation(.snappy(duration: 0.2), value: confirmProbe)
    .animation(.snappy(duration: 0.2), value: editingModel)
  }

  private var summary: String {
    if settings.resolvedPath == nil { return "未检测到可执行文件，可手动选择程序。" }
    if settings.agent.isCustomACP { return "ACP · 仅用于明确授权的 Chat" }
    return settings.model.map { "默认模型 · " + $0 } ?? "跟随 Agent 自身的默认模型"
  }
  private func chooseProgram() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = false
    panel.showsHiddenFiles = true
    if panel.runModal() == .OK, let url = panel.url {
      save(enabled: true, path: url.path, model: settings.model)
    }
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
      guard let db = workspace.db else {
        checking = false
        return
      }
      do { _ = try await workspace.readySettings(agent) } catch {
        feedback = error.localizedDescription
        checking = false
        return
      }
      if live {
        do {
          let name = try await Task.detached { try db.testModel(agent) }.value
          feedback = "模型已响应 · " + name
        } catch { feedback = error.localizedDescription }
      } else {
        let report: [String: String]
        do { report = try await Task.detached { try db.diagnose(agent) }.value } catch {
          feedback = error.localizedDescription
          checking = false
          return
        }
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

private struct StateTag: View {
  let settings: LocalAgentSettings
  var body: some View {
    let (text, color): (String, Color) =
      settings.resolvedPath == nil
      ? ("未找到", .orange) : settings.enabled ? ("已启用", .green) : ("已停用", .secondary)
    HStack(spacing: 4) {
      Circle().fill(color).frame(width: 6, height: 6)
      Text(text)
    }
    .font(.caption2.weight(.medium))
    .foregroundStyle(color)
    .padding(.horizontal, 6)
    .padding(.vertical, 2)
    .background(color.opacity(0.12), in: Capsule())
  }
}

private struct AgentModelEditor: View {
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
    (settings.agent == .opencode || settings.acp != nil) && settings.available
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("默认模型").font(.subheadline.weight(.semibold))
      TextField("留空以使用 Agent 自己的默认模型", text: $model)
        .textFieldStyle(.roundedBorder)
      if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
      if listsModels && !models.isEmpty {
        TextField("搜索本机模型", text: $search).textFieldStyle(.roundedBorder)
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
                  Text(name).font(.system(.callout, design: .monospaced))
                  Spacer()
                  if name == model { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                }
              }
              .buttonStyle(RowButtonStyle(selected: name == model))
            }
          }
          .padding(4)
        }
        .frame(height: 180)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 8))
      }
      HStack {
        Spacer()
        Button("取消") { close() }
        Button("保存") {
          if save(model) { close() } else { status = "无法保存，请检查模型名称。" }
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(12)
    .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.corner))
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

private struct ACPRegistrationCard: View {
  @ObservedObject var workspace: Workspace
  let close: () -> Void
  @State private var candidates = [ACPCandidate]()
  @State private var choice = ""
  @State private var key = ""
  @State private var launcher = ""
  @State private var arguments = ""
  @State private var working = false
  @State private var failure = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("添加 ACP Agent", systemImage: "point.3.connected.trianglepath.dotted")
          .font(.headline)
        Spacer()
        Button {
          close()
        } label: {
          Image(systemName: "xmark").foregroundStyle(.secondary)
        }.buttonStyle(.plain).disabled(working).accessibilityLabel("关闭")
      }
      Picker("本机程序", selection: $choice) {
        Text("自定义程序").tag("")
        ForEach(candidates) { Text($0.command).tag($0.id) }
      }.accessibilityIdentifier("acp-candidate")
      if choice.isEmpty {
        TextField("标识（小写字母、数字、短横线）", text: $key)
          .textFieldStyle(.roundedBorder)
          .accessibilityIdentifier("acp-key")
        HStack {
          TextField("命令名称", text: $launcher)
            .textFieldStyle(.roundedBorder)
            .accessibilityIdentifier("acp-program")
          Button("选择程序…") {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = false
            if panel.runModal() == .OK, let file = panel.url { launcher = file.path }
          }
        }
        TextField("启动参数，每行一个", text: $arguments, axis: .vertical)
          .textFieldStyle(.roundedBorder)
          .lineLimit(1...5)
      }
      Text("连接测试会启动所选程序并协商 ACP v1。通用启动器仅用于明确授权的 Chat。")
        .font(.caption).foregroundStyle(.secondary)
      if !failure.isEmpty { NoticeBanner(text: failure, tint: .red) }
      HStack {
        Spacer()
        Button("取消") { close() }.disabled(working)
        Button {
          register()
        } label: {
          HStack(spacing: 6) {
            if working { ProgressView().controlSize(.small) }
            Text(working ? "正在连接…" : "测试并添加")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(working || (choice.isEmpty && (key.isEmpty || launcher.isEmpty)))
        .accessibilityIdentifier("acp-register")
      }
    }
    .padding(16)
    .modifier(Card())
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
    )
    .transition(.move(edge: .top).combined(with: .opacity))
    .task {
      guard let db = workspace.db else { return }
      do {
        db.useEnvironment(await ShellEnvironment.shared.snapshot())
        candidates = try await Task.detached { try db.discoverACP() }.value
        choice =
          candidates.first(where: { c in
            !workspace.localAgents.contains { $0.agent.rawValue == "acp." + c.id }
          })?.id ?? ""
      } catch { failure = error.localizedDescription }
    }
  }

  private func register() {
    guard let db = workspace.db else { return }
    let preset = candidates.first { $0.id == choice }
    let id = preset?.id ?? key
    let command = preset?.command ?? launcher
    let args = preset?.arguments ?? arguments.split(separator: "\n").map(String.init)
    working = true
    failure = ""
    Task {
      defer { working = false }
      do {
        _ = try await Task.detached {
          try db.registerACP(key: id, command: command, arguments: args)
        }.value
        workspace.refreshAgents()
        close()
      } catch { failure = error.localizedDescription }
    }
  }
}
