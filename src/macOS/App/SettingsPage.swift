import AppKit
import LoomCore
import SwiftUI

/// Agent settings as a page of the main window. Editors and confirmations open
/// inline in the row they belong to.
struct SettingsPage: View {
  @ObservedObject var workspace: Workspace
  @State private var addingACP = false
  var body: some View {
    VStack(spacing: 0) {
      PageHeader(workspace: workspace, title: "设置") {
        Text("本机 Agent · 桌面与命令行共享").font(Typo.caption).foregroundStyle(Palette.text3)
      } actions: {
        Button {
          workspace.hydrateEnvironment(refresh: true)
        } label: {
          Label("重新检测", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.loom(.ghost, small: true))
        Button {
          withAnimation(.snappy(duration: 0.2)) { addingACP = true }
        } label: {
          Label("添加 ACP Agent", systemImage: "plus")
        }
        .buttonStyle(.loom(.primary, small: true))
        .disabled(addingACP)
        .accessibilityIdentifier("add-acp")
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if let warning = workspace.environmentWarning {
            NoticeBanner(text: warning, symbol: "info.circle.fill", tint: Palette.accent)
          }
          if addingACP {
            ACPRegistrationCard(workspace: workspace) {
              withAnimation(.snappy(duration: 0.2)) { addingACP = false }
            }
          }
          SectionLabel(text: "AGENT")
            .padding(.leading, 4)
            .padding(.top, 4)
          VStack(spacing: 0) {
            ForEach(Array(workspace.localAgents.enumerated()), id: \.element.id) { index, settings in
              if index > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 64) }
              LocalAgentRow(workspace: workspace, settings: settings)
            }
            if workspace.localAgents.isEmpty {
              HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在检测本机 Agent…").font(Typo.ui).foregroundStyle(Palette.text2)
              }
              .frame(maxWidth: .infinity)
              .padding(28)
            }
          }
          .card()
          HStack(spacing: 6) {
            Image(systemName: "lightbulb")
            Text("打开开关即可在 Chat、Research 和终端中使用。排查启动问题时，可在终端运行 loom agent list。")
          }
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .padding(.leading, 4)
          NotificationSettings()
        }
        .frame(maxWidth: Theme.readingWidth)
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
      }
    }
    .background(Palette.canvas)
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
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        AgentAvatar(agent: settings.agent, size: 36)
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(settings.agent.name).font(Typo.heading).foregroundStyle(Palette.text)
            StateTag(settings: settings)
          }
          Text(summary).font(Typo.caption).foregroundStyle(Palette.text2)
          if let path = settings.resolvedPath {
            Text(path)
              .font(Typo.monoSmall)
              .foregroundStyle(Palette.text3)
              .lineLimit(1)
              .truncationMode(.middle)
              .textSelection(.enabled)
          }
        }
        Spacer(minLength: 8)
        if checking { ProgressView().controlSize(.small) }
        if settings.resolvedPath == nil {
          Button("选择程序…") { chooseProgram() }.buttonStyle(.loom(small: true))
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
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(Palette.text2)
              .frame(width: 28, height: 28)
              .background(Palette.hover, in: RoundedRectangle(cornerRadius: 7))
              .contentShape(Rectangle())
          }
          .menuStyle(.button)
      .buttonStyle(.plain)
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
        ).toggleStyle(.switch).controlSize(.small).tint(settings.agent.tint).labelsHidden().disabled(settings.resolvedPath == nil)
          .accessibilityIdentifier("enable-" + settings.agent.rawValue)
      }
      if !feedback.isEmpty {
        Text(feedback)
          .font(Typo.ui)
          .foregroundStyle(Palette.text)
          .textSelection(.enabled)
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
          .padding(.leading, 48)
      }
      if confirmProbe {
        HStack(spacing: 10) {
          Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Palette.warning)
          Text("向当前模型发送一个最小只读请求？这会使用账户额度。")
            .font(Typo.ui)
            .foregroundStyle(Palette.text)
            .layoutPriority(1)
          Spacer(minLength: 8)
          Button("取消") { confirmProbe = false }.buttonStyle(.loom(.ghost, small: true))
          Button("测试模型") {
            confirmProbe = false
            checkConnection(live: true)
          }.buttonStyle(.loom(.primary, small: true))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Palette.warning.opacity(0.09), in: RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(
          RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.warning.opacity(0.25), lineWidth: 1)
        )
        .padding(.leading, 48)
      }
      if editingModel {
        AgentModelEditor(settings: settings, db: workspace.db) { model in
          save(enabled: settings.enabled, path: settings.path, model: model)
        } close: {
          editingModel = false
        }
        .padding(.leading, 48)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 14)
    .animation(.snappy(duration: 0.2), value: confirmProbe)
    .animation(.snappy(duration: 0.2), value: editingModel)
    .task {
      // Sent here by a failure card: check this agent at once.
      if workspace.checkAgent == settings.agent {
        workspace.checkAgent = nil
        checkConnection()
      }
    }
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
      ? ("未找到", Palette.warning) : settings.enabled ? ("已启用", Palette.success) : ("已停用", Palette.text3)
    StatusPill(text: text, tint: color)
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
        Image(systemName: "point.3.connected.trianglepath.dotted")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Palette.accent)
          .frame(width: 28, height: 28)
          .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 7))
        Text("添加 ACP Agent").font(Typo.heading).foregroundStyle(Palette.text)
        Spacer()
        Button {
          close()
        } label: {
          Image(systemName: "xmark")
        }.buttonStyle(.icon).disabled(working).accessibilityLabel("关闭")
      }
      Picker("本机程序", selection: $choice) {
        Text("自定义程序").tag("")
        ForEach(candidates) { Text($0.command).tag($0.id) }
      }
      .font(Typo.ui)
      .accessibilityIdentifier("acp-candidate")
      if choice.isEmpty {
        TextField("标识（小写字母、数字、短横线）", text: $key)
          .textFieldStyle(.loom)
          .accessibilityIdentifier("acp-key")
        HStack {
          TextField("命令名称", text: $launcher)
            .textFieldStyle(.loomMono)
            .accessibilityIdentifier("acp-program")
          Button("选择程序…") {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = false
            if panel.runModal() == .OK, let file = panel.url { launcher = file.path }
          }
          .buttonStyle(.loom(small: true))
        }
        TextField("启动参数，每行一个", text: $arguments, axis: .vertical)
          .textFieldStyle(.loomMono)
          .lineLimit(1...5)
      }
      Text("连接测试会启动所选程序并协商 ACP v1。通用启动器仅用于明确授权的 Chat。")
        .font(Typo.caption).foregroundStyle(Palette.text3)
      if !failure.isEmpty { NoticeBanner(text: failure, tint: Palette.danger) }
      HStack {
        Spacer()
        Button("取消") { close() }.buttonStyle(.loom(.ghost, small: true)).disabled(working)
        Button {
          register()
        } label: {
          HStack(spacing: 6) {
            if working { ProgressView().controlSize(.small) }
            Text(working ? "正在连接…" : "测试并添加")
          }
        }
        .buttonStyle(.loom(.primary, small: true))
        .disabled(working || (choice.isEmpty && (key.isEmpty || launcher.isEmpty)))
        .accessibilityIdentifier("acp-register")
      }
    }
    .padding(18)
    .card()
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1)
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
