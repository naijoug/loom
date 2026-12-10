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

  private var label: String {
    if !workspace.model.isEmpty { return workspace.model }
    return workspace.selectedAgent?.model ?? "默认模型"
  }

  var body: some View {
    ChipPicker(
      label: ControlLabel(text: label, symbol: "cpu"), id: "composer-model", help: "模型"
    ) { close in
      ModelPanel(workspace: workspace, agent: workspace.agent, close: close)
    }
  }
}

private struct ModelPanel: View {
  @ObservedObject var workspace: Workspace
  let agent: Agent
  let close: () -> Void
  @State private var query = ""
  @State private var custom = ""

  private var settings: LocalAgentSettings? { workspace.localAgents.first { $0.agent == agent } }
  private var models: [String] { workspace.modelLists[agent] ?? [] }
  private var shown: [String] {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    return q.isEmpty ? models : models.filter { $0.lowercased().contains(q) }
  }
  private var footer: String {
    switch agent {
    case .claude: "Claude Code 没有模型列表命令，这里是它支持的别名，也可以输入完整模型名。"
    default: "列表来自本机 \(agent.name)。只对新对话生效。"
    }
  }

  var body: some View {
    PickerPanel(title: "\(agent.name) 模型", footer: footer, width: 320) {
      PickerRow(
        title: "默认",
        detail: settings?.model.map { "Loom 设置中的默认模型：\($0)" } ?? "使用 \(agent.name) 自身配置的模型",
        selected: workspace.model.isEmpty, id: "model-option-default"
      ) {
        workspace.model = ""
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
              title: name, mono: true, selected: workspace.model == name, id: "model-option-\(name)"
            ) {
              workspace.model = name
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
    workspace.model = name
    close()
  }
}

// MARK: - Permission mode

struct AccessChoice: View {
  @ObservedObject var workspace: Workspace
  let isACP: Bool
  let readTitle: String
  let writeTitle: String

  private var writeDetail: String {
    if isACP { return "ACP 程序使用自身的本机工具权限，每条消息发送前需确认。" }
    return workspace.selectedAgent?.toolApprovals == true
      ? "Agent 可以修改项目文件，每次操作单独请求审批。只对下一条消息生效。"
      : "Agent 可以在本回合修改项目文件。只对下一条消息生效，发送后恢复只读。"
  }

  var body: some View {
    ChipPicker(
      label: ControlLabel(
        text: workspace.writeAccess ? writeTitle : readTitle,
        symbol: workspace.writeAccess ? "pencil" : (isACP ? "lock.slash" : "lock"),
        tint: workspace.writeAccess ? Palette.warning : nil),
      id: "turn-write", help: "权限模式"
    ) { close in
      PickerPanel(title: "权限模式") {
        PickerRow(
          title: readTitle,
          detail: isACP ? "不授予 ACP 程序工具权限，消息无法发送。" : "Agent 只能读取项目，不会修改任何文件。",
          selected: !workspace.writeAccess, id: "write-mode-read"
        ) {
          workspace.writeAccess = false
          close()
        } icon: {
          PickerSymbol(name: isACP ? "lock.slash" : "lock")
        }
        PickerRow(
          title: writeTitle, detail: writeDetail, selected: workspace.writeAccess,
          id: "write-mode-write"
        ) {
          workspace.writeAccess = true
          close()
        } icon: {
          PickerSymbol(name: "pencil", tint: Palette.warning)
        }
      }
    }
  }
}
