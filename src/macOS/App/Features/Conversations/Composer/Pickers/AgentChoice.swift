import LoomCore
import SwiftUI

/// Composer chip that picks who does the work in a new conversation: an installed agent, or the
/// Loom Agent through one of the configured model providers. Both groups sit side by side.

struct AgentChoice: View {
  @ObservedObject var workspace: Workspace

  private var label: String {
    guard workspace.agent == .loom else { return workspace.selectedAgent?.agent.name ?? "Agent" }
    // The Loom badge already says which agent; the chip names the provider.
    return workspace.loomProvider?.name ?? "Loom Agent"
  }

  private var installed: [LocalAgentSettings] { workspace.composers.filter { $0.agent != .loom } }
  private var loomEnabled: Bool { workspace.composers.contains { $0.agent == .loom } }

  var body: some View {
    ChipPicker(
      label: ControlLabel(text: label, symbol: "", tint: workspace.agent.tint, agent: workspace.agent),
      id: "composer-agent", help: "Agent"
    ) { close in
      PickerPanel(title: "Agent", footer: "对话开始后 Agent 固定；Loom Agent 的服务商可在模型里切换。", width: 320) {
        if !installed.isEmpty {
          PickerSection(title: "本机 Agent")
          ForEach(installed) { settings in
            PickerRow(
              title: settings.agent.name,
              detail: settings.model.map { "默认模型 \($0)" } ?? "使用 Agent 自身的登录与模型",
              selected: settings.agent == workspace.agent,
              id: "agent-option-\(settings.agent.rawValue)"
            ) {
              if workspace.agent != settings.agent {
                workspace.agent = settings.agent
                workspace.model = ""
              }
              close()
            } icon: {
              AgentBadge(agent: settings.agent, size: 22)
            }
          }
        }
        if loomEnabled {
          PickerSection(title: "Loom Agent · 服务商")
          ForEach(workspace.providers) { provider in
            let model = workspace.firstModel(of: provider)
            PickerRow(
              title: provider.name,
              detail: model.map { $0 + " · " + keyNote(provider) } ?? "先在设置里填默认模型",
              selected: workspace.agent == .loom && workspace.loomProvider?.id == provider.id,
              id: "agent-provider-\(provider.id)"
            ) {
              workspace.agent = .loom
              workspace.model = model.map { ProviderModel(provider: provider.id, model: $0).value } ?? ""
              close()
            } icon: {
              AgentBadge(agent: .loom, size: 22)
            }
            .disabled(model == nil)
          }
          if workspace.providers.isEmpty {
            PickerRow(
              title: "添加服务商…", detail: "DeepSeek、OpenAI、Gemini 的 API Key，或本机中转地址",
              selected: false, id: "agent-add-provider"
            ) {
              workspace.agent = .loom
              workspace.model = ""
              workspace.openSettings(.providers)
              close()
            } icon: {
              PickerSymbol(name: "key.horizontal", tint: Palette.accent)
            }
          }
        }
      }
      .task { if loomEnabled { workspace.loadModels(.loom) } }
    }
  }

  private func keyNote(_ p: ModelProvider) -> String {
    if p.hasKey { return "Key 已保存" }
    if let env = p.keyEnv { return "$" + env }
    return p.isLocal ? "本机" : "缺少 Key"
  }
}

/// Small group heading inside a picker panel.
struct PickerSection: View {
  let title: String
  var body: some View {
    Text(title)
      .font(Typo.caption)
      .foregroundStyle(Palette.text3)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 8)
      .padding(.top, 8)
      .padding(.bottom, 2)
  }
}
