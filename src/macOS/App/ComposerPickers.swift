import LoomCore
import SwiftUI

// Pickers in the composer's control row. Each is a chip that opens a panel attached to it;
// the panel lists choices with an explanation and marks the current one.

/// A composer chip that opens an attached panel.
struct ChipPicker<Panel: View>: View {
  let label: ControlLabel
  let id: String
  var help: String? = nil
  @ViewBuilder let panel: (_ close: @escaping () -> Void) -> Panel
  @State private var open = false

  var body: some View {
    Button { open.toggle() } label: { label }
      .buttonStyle(.plain)
      .fixedSize()
      .help(help ?? "")
      .accessibilityIdentifier(id)
      .popover(isPresented: $open, arrowEdge: .top) {
        panel { open = false }
      }
  }
}

/// Panel frame: a small heading, the choices and an optional footnote.
struct PickerPanel<Content: View>: View {
  let title: String
  var footer: String? = nil
  var width: CGFloat = 300
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title)
        .font(Typo.caption.weight(.semibold))
        .foregroundStyle(Palette.text3)
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 6)
      VStack(spacing: 2) { content }
        .padding(.horizontal, 6)
      if let footer {
        Rectangle().fill(Palette.line).frame(height: 1).padding(.top, 6)
        Text(footer)
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 14)
          .padding(.top, 8)
      }
    }
    .padding(.bottom, 10)
    .frame(width: width, alignment: .leading)
  }
}

/// One choice: icon, name, optional explanation and a check when selected.
struct PickerRow<Icon: View>: View {
  let title: String
  var detail: String? = nil
  var mono = false
  let selected: Bool
  var id: String? = nil
  let action: () -> Void
  @ViewBuilder let icon: Icon
  @Environment(\.agentSkin) private var skin

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        icon.frame(width: 22, height: 22)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(mono ? .system(size: 12.5, design: .monospaced) : Typo.uiMedium)
            .foregroundStyle(Palette.text)
            .lineLimit(1)
            .truncationMode(.middle)
          if let detail {
            Text(detail)
              .font(Typo.caption)
              .foregroundStyle(Palette.text2)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        Spacer(minLength: 6)
        if selected {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(skin.primary)
        }
      }
      .padding(.vertical, 6)
    }
    .buttonStyle(RowButtonStyle(selected: selected))
    .accessibilityIdentifier(id ?? "")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// Rows that scroll past a fixed height. A bare ScrollView collapses inside a popover, so
/// short lists are laid out directly and long ones get an explicit height.
struct PickerList<Content: View>: View {
  let count: Int
  var visible = 8
  @ViewBuilder let content: Content
  var body: some View {
    if count <= visible {
      VStack(spacing: 2) { content }
    } else {
      ScrollView {
        VStack(spacing: 2) { content }
      }
      .frame(height: CGFloat(visible) * 36 + 16)
    }
  }
}

/// Plain symbol in the icon slot of a row.
struct PickerSymbol: View {
  let name: String
  var tint: Color = Palette.text2
  var body: some View {
    Image(systemName: name)
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(tint)
      .frame(width: 22, height: 22)
      .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
  }
}

// MARK: - Project

struct ProjectChoice: View {
  @ObservedObject var workspace: Workspace

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: workspace.projectName ?? (workspace.kind == .research ? "无项目" : "选择项目"),
        symbol: "folder"),
      id: "composer-project", help: "项目"
    ) { close in
      PickerPanel(title: "项目", footer: "Agent 在所选项目文件夹中工作。", width: 320) {
        if workspace.kind == .research {
          PickerRow(
            title: "无项目", detail: "只回答问题，不读取任何文件夹。",
            selected: workspace.project == nil, id: "project-option-none"
          ) {
            workspace.project = nil
            close()
          } icon: {
            PickerSymbol(name: "circle.dashed")
          }
        }
        PickerList(count: workspace.projects.count, visible: 6) {
            ForEach(workspace.projects) { project in
              PickerRow(
                title: project.name,
                detail: (project.path as NSString).abbreviatingWithTildeInPath,
                selected: workspace.project == project.id, id: "project-option-\(project.name)"
              ) {
                workspace.project = project.id
                close()
              } icon: {
                PickerSymbol(name: "folder")
              }
            }
        }
        Button {
          close()
          workspace.addProject()
        } label: {
          Label("打开项目文件夹…", systemImage: "plus")
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityIdentifier("project-add")
      }
    }
  }
}

// MARK: - Agent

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

struct ModelChoice: View {
  @ObservedObject var workspace: Workspace

  var recovery = false

  private var label: String {
    if recovery { return "更换模型" }
    if let change = workspace.pendingModel {
      return "下轮使用 \(change.target ?? "默认模型")"
    }
    if let item = workspace.item { return item.model ?? "默认模型" }
    if !workspace.model.isEmpty { return workspace.model }
    return workspace.selectedAgent?.model ?? "默认模型"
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

private struct ModelPanel: View {
  @ObservedObject var workspace: Workspace
  let agent: Agent
  let conversation: String?
  let close: () -> Void
  @State private var query = ""
  @State private var custom = ""

  private var settings: LocalAgentSettings? { workspace.localAgents.first { $0.agent == agent } }
  private var models: [String] { workspace.modelLists[agent] ?? [] }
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
    default: "列表来自本机 \(agent.name)。只对新对话生效。"
    }
  }

  var body: some View {
    PickerPanel(title: "\(agent.name) 模型", footer: footer, width: 320) {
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
              title: name, mono: true, selected: selection == name, id: "model-option-\(name)"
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
    let name = custom.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    workspace.chooseModel(name, for: conversation)
    close()
  }
}

// MARK: - Permission mode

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
    case .ask: return "编辑文件、运行命令前逐项询问你，你决定允许或拒绝。"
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
