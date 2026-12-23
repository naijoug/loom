import LoomCore
import SwiftUI

/// Editing a project's checks: the commands, and whether Loom runs them after each turn and
/// hands failures back to the agent.
struct CheckSettingsSheet: View {
  private struct Row: Identifiable {
    let id = UUID()
    var name = "", command = ""
  }
  @ObservedObject var workspace: Workspace
  @Environment(\.dismiss) private var dismiss
  @State private var rows = [Row]()
  @State private var auto = false
  @State private var rounds = 3
  @State private var failure: String?
  @State private var saving = false

  private var commands: Set<String> {
    Set(rows.map { $0.command.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
  }
  private var suggestions: [ProjectCheck] {
    (workspace.checkSettings?.suggestions ?? []).filter { !commands.contains($0.command) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 4) {
        Text("项目检查").font(Typo.heading)
        Text("用来确认项目仍然正常的命令，例如构建和测试。按顺序在项目目录里运行，第一项失败后停止。")
          .font(Typo.caption).foregroundStyle(Palette.text2)
      }
      VStack(spacing: 6) {
        ForEach($rows) { $row in
          HStack(spacing: 6) {
            TextField("名称", text: $row.name).textFieldStyle(.loom).frame(width: 120)
            TextField("命令，例如 swift test", text: $row.command).textFieldStyle(.loomMono)
              .accessibilityIdentifier("check-command")
            Button { rows.removeAll { $0.id == row.id } } label: { Image(systemName: "minus.circle") }
              .buttonStyle(.icon).help("删除").accessibilityLabel("删除检查")
          }
        }
      }
      HStack(spacing: 6) {
        Button { rows.append(Row()) } label: { Label("添加命令", systemImage: "plus") }
          .buttonStyle(.loom(small: true)).accessibilityIdentifier("check-add")
        ForEach(suggestions, id: \.command) { s in
          Button { rows.append(Row(name: s.name, command: s.command)) } label: {
            Text("+ " + s.command).font(Typo.monoSmall)
          }
          .buttonStyle(.loom(.ghost, small: true)).help("根据项目文件建议，点击添加")
        }
      }
      Divider()
      VStack(alignment: .leading, spacing: 6) {
        Toggle("每个回合改动文件后自动检查", isOn: $auto)
          .toggleStyle(.switch).controlSize(.small).disabled(commands.isEmpty)
          .accessibilityIdentifier("check-auto")
        Stepper("失败时交给 Agent 修复，最多连续 \(rounds) 次", value: $rounds, in: 1...ProjectCheckRules.maximumRounds)
          .disabled(!auto || commands.isEmpty)
        Text("检查以你的身份直接运行，不经过审批，也会执行 Agent 刚改过的代码。修复回合沿用上一回合的权限，会消耗用量。")
          .font(Typo.caption).foregroundStyle(Palette.text3)
      }
      .font(Typo.ui)
      if let failure { NoticeBanner(text: failure) }
      HStack {
        Spacer()
        Button("取消") { dismiss() }.buttonStyle(.loom()).keyboardShortcut(.cancelAction)
        Button("保存", action: save).buttonStyle(.loom(.primary)).disabled(saving)
          .keyboardShortcut(.defaultAction).accessibilityIdentifier("check-save")
      }
    }
    .padding(18)
    .frame(width: 600)
    .background(Palette.surface)
    .onAppear {
      guard let current = workspace.checkSettings else { return }
      rows = current.checks.map { Row(name: $0.name, command: $0.command) }
      if rows.isEmpty { rows = [Row()] }
      auto = current.auto
      rounds = current.rounds
    }
  }

  private func save() {
    guard let project = workspace.reviewProject else { return }
    let settings = ProjectCheckSettings(
      checks: rows.map { .init(name: $0.name, command: $0.command) }, auto: auto, rounds: rounds)
    saving = true
    Task {
      do {
        try await workspace.background { _ = try $0.saveCheckSettings(project, settings) }
        workspace.refreshChecks()
        dismiss()
      } catch { failure = error.localizedDescription }
      saving = false
    }
  }
}
