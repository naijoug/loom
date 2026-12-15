import LoomCore
import SwiftUI

/// Composer chip and panel for picking or switching the model.

struct ModelChoice: View {
  @ObservedObject var workspace: Workspace

  var recovery = false

  private var label: String {
    if recovery { return "更换模型" }
    if let change = workspace.pendingModel {
      return "下轮使用 \(change.target ?? "默认模型")"
    }
    let value = workspace.item.map { $0.model } ?? (workspace.model.isEmpty ? workspace.selectedAgent?.model : workspace.model)
    // Loom Agent models read without the provider, which the agent chip already names.
    if workspace.activeAgent == .loom {
      return value.flatMap(ProviderModel.init)?.model
        ?? workspace.loomProvider.flatMap { workspace.firstModel(of: $0) } ?? "选择模型"
    }
    return value ?? "默认模型"
  }

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: label, symbol: "cpu", tint: workspace.pendingModel == nil ? nil : workspace.activeAgent.tint),
      id: recovery ? "failure-model" : "composer-model", help: label
    ) { close in
      ModelPanel(
        workspace: workspace, agent: workspace.activeAgent, conversation: workspace.selected, close: close)
    }
    .id(workspace.draftKey)
    .disabled(workspace.modelBusy)
  }
}

struct ModelPanel: View {
  @ObservedObject var workspace: Workspace
  let agent: Agent
  let conversation: String?
  let close: () -> Void
  @State private var query = ""
  @State private var custom = ""

  private var settings: LocalAgentSettings? { workspace.localAgents.first { $0.agent == agent } }
  /// For the Loom Agent, only the current provider's models, as `provider/model` values.
  private var models: [String] {
    let all = workspace.modelLists[agent] ?? []
    guard agent == .loom, let p = workspace.loomProvider else { return all }
    return all.filter { ProviderModel($0)?.provider == p.id }
  }
  private func title(_ value: String) -> String {
    agent == .loom ? ProviderModel(value)?.model ?? value : value
  }
  private var shown: [String] {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    return q.isEmpty ? models : models.filter { $0.lowercased().contains(q) }
  }
  private var selection: String? {
    if let change = workspace.pendingModel { return change.target }
    if let item = workspace.item { return item.model }
    return workspace.model.isEmpty ? nil : workspace.model
  }

  private var footer: String {
    if conversation != nil {
      return "发送或重试后仅对本会话生效。切换模型时会用最近的成功问答重建上下文。"
    }
    return switch agent {
    case .claude: "Claude Code 没有模型列表命令，这里是它支持的别名，也可以输入完整模型名。"
    case .loom: "来自 Agent 设置里的模型服务商，格式为「服务商/模型」。只对新对话生效。"
    default: "列表来自本机 \(agent.name)。只对新对话生效。"
    }
  }

  var body: some View {
    PickerPanel(
      title: agent == .loom ? "\(workspace.loomProvider?.name ?? "Loom Agent") 模型" : "\(agent.name) 模型",
      footer: footer, width: 320
    ) {
      PickerRow(
        title: "默认",
        detail: settings?.model.map { "Loom 设置中的默认模型：\($0)" } ?? "使用 \(agent.name) 自身配置的模型",
        selected: selection == nil, id: "model-option-default"
      ) {
        workspace.chooseModel(nil, for: conversation)
        close()
      } icon: {
        PickerSymbol(name: "sparkles", tint: agent.tint)
      }
      if models.count > 8 {
        SearchField(text: $query, prompt: "搜索模型").padding(.horizontal, 4).padding(.vertical, 4)
      }
      list
      HStack(spacing: 6) {
        TextField("输入模型名", text: $custom)
          .textFieldStyle(.loomMono)
          .onSubmit(useCustom)
          .accessibilityIdentifier("model-custom")
        Button("使用", action: useCustom)
          .buttonStyle(.loom(small: true))
          .disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
      }
      .padding(.horizontal, 4)
      .padding(.top, 6)
    }
    .task { workspace.loadModels(agent) }
  }

  @ViewBuilder private var list: some View {
    if workspace.loadingModels.contains(agent) && models.isEmpty {
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("正在读取本机模型…").font(Typo.caption).foregroundStyle(Palette.text2)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
    } else if let failure = workspace.modelFailures[agent] {
      HStack(alignment: .top, spacing: 8) {
        Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.warning)
        VStack(alignment: .leading, spacing: 4) {
          Text(failure).font(Typo.caption).foregroundStyle(Palette.text2)
            .fixedSize(horizontal: false, vertical: true)
          Button("重试") { workspace.loadModels(agent, refresh: true) }
            .buttonStyle(.loom(small: true))
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
    } else if !shown.isEmpty {
      PickerList(count: shown.count) {
          ForEach(shown, id: \.self) { name in
            PickerRow(
              title: title(name), mono: true, selected: selection == name, id: "model-option-\(name)"
            ) {
              workspace.chooseModel(name, for: conversation)
              close()
            } icon: {
              PickerSymbol(name: "cpu")
            }
          }
      }
    } else if !models.isEmpty {
      Text("没有匹配的模型").font(Typo.caption).foregroundStyle(Palette.text3)
        .padding(.horizontal, 10).padding(.vertical, 6)
    }
  }

  private func useCustom() {
    var name = custom.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    // A bare model name for the Loom Agent belongs to the current provider.
    if agent == .loom, let p = workspace.loomProvider,
      !workspace.providers.contains(where: { name.hasPrefix($0.id + "/") })
    {
      name = ProviderModel(provider: p.id, model: name).value
    }
    workspace.chooseModel(name, for: conversation)
    close()
  }
}

// MARK: - Permission mode
