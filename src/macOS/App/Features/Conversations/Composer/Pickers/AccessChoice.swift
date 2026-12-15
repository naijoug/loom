import LoomCore
import SwiftUI

/// Composer chip for the permission mode (ask / auto / full).

struct AccessChoice: View {
  @ObservedObject var workspace: Workspace
  private var agent: Agent { workspace.selectedAgent?.agent ?? workspace.agent }
  private var current: AccessMode { workspace.access(for: agent) }

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: current.title, symbol: current.symbol,
        tint: current == .ask ? nil : current.tint),
      id: "turn-access", help: "遇到需要审批的操作时由谁决定"
    ) { close in
      PickerPanel(title: "遇到需要审批的操作时", footer: "仅对本次对话生效。全部授权在重启 Loom 后恢复为问我。", width: 320) {
        ForEach(AccessMode.chat, id: \.self) { mode in
          let supported = agent.supports(mode)
          PickerRow(
            title: mode.title,
            detail: supported ? mode.detail(agent) : "\(agent.name) 没有自动审核，暂不可用。",
            selected: current == mode, id: "access-mode-" + mode.rawValue
          ) {
            workspace.access = mode
            close()
          } icon: {
            PickerSymbol(name: mode.symbol, tint: mode.tint)
          }
          .disabled(!supported)
          .opacity(supported ? 1 : 0.45)
        }
      }
    }
  }
}

extension AccessMode {
  var title: String {
    switch self {
    case .read: "只读"
    case .ask: "问我"
    case .auto: "自动审核"
    case .full: "全部授权"
    }
  }
  var symbol: String {
    switch self {
    case .read: "lock"
    case .ask: "hand.raised"
    case .auto: "checkmark.shield"
    case .full: "bolt.shield"
    }
  }
  var tint: Color {
    switch self {
    case .read, .ask: Palette.text2
    case .auto: Palette.accent
    case .full: Palette.warning
    }
  }
  func detail(_ agent: Agent) -> String {
    switch self {
    case .read: return "只能读取项目，不修改文件。"
    case .ask:
      // Codex's workspace-write sandbox lets it edit inside the project without asking.
      return agent == .codex
        ? "Codex 可在项目内直接编辑文件、运行沙箱内的命令；需要越出项目、联网或提权时才询问你。每回合的改动都会记录，可在回合下方查看。"
        : "编辑文件、运行命令前逐项询问你，你决定允许或拒绝。"
    case .auto:
      return agent == .codex
        ? "Codex 自动审核每个请求，在工作区沙箱内放行安全操作。"
        : "Claude Code 的 auto 模式自动判断并放行安全操作，有风险的会被拦下。"
    case .full:
      return agent == .codex
        ? "不再审批，也不使用沙箱：Codex 可读写任意文件、联网、运行任何命令。只用于可信项目。"
        : "不再审批：\(agent.name) 可直接编辑文件、运行命令。只用于可信项目。"
    }
  }
}
