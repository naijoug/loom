import AppKit
import LoomCore
import SwiftUI

/// One installed agent in settings: enable switch, program path, model and connection check.

struct LocalAgentRow: View {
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
          if let path = settings.resolvedPath, settings.agent != .loom {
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
        if settings.resolvedPath == nil && settings.agent == .loom {
          Button("添加服务商") { workspace.openSettings(.providers) }.buttonStyle(.loom(small: true))
        } else if settings.resolvedPath == nil {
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
            if settings.agent != .loom {
              Divider()
              Button("选择程序…") { chooseProgram() }
            }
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
    if settings.agent == .loom {
      if settings.resolvedPath == nil { return "Loom 自带的 Agent，添加模型服务商后可用。" }
      return "Loom 自带 · " + (settings.model.map { "默认模型 " + $0 } ?? "使用第一个服务商的默认模型")
    }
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

struct StateTag: View {
  let settings: LocalAgentSettings
  var body: some View {
    let (text, color): (String, Color) =
      settings.resolvedPath == nil
      ? (settings.agent == .loom ? "未配置服务商" : "未找到", Palette.warning) : settings.enabled ? ("已启用", Palette.success) : ("已停用", Palette.text3)
    StatusPill(text: text, tint: color)
  }
}
