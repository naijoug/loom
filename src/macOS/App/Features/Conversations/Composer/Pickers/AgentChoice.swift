import LoomCore
import SwiftUI

/// Composer chip that picks the agent for a new conversation.

struct AgentChoice: View {
  @ObservedObject var workspace: Workspace

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: workspace.selectedAgent?.agent.name ?? "Agent", symbol: "",
        tint: workspace.agent.tint, agent: workspace.agent),
      id: "composer-agent", help: "Agent"
    ) { close in
      PickerPanel(title: "Agent", footer: "对话开始后 Agent 固定，不能再切换。") {
        ForEach(workspace.composers) { settings in
          PickerRow(
            title: settings.agent.name,
            detail: settings.model.map { "默认模型 \($0)" } ?? "使用 Agent 自身的默认模型",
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
    }
  }
}

// MARK: - Model
