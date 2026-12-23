import LoomCore
import SwiftUI

/// Project checks: a run's state as one line, its live output, and the bar in the review panel.

/// "检查失败：测试" with what can be done about it.
struct CheckRunRow: View {
  @ObservedObject var workspace: Workspace
  let run: CheckRun
  let handBack: (CheckRun.Step) -> Void
  let rerun: () -> Void
  @State private var open = false

  var body: some View {
    HStack(spacing: 8) {
      Button { open = true } label: {
        HStack(spacing: 6) {
          CheckIcon(state: run.state)
          Text(title)
          if let note = run.note { Text(note).foregroundStyle(Palette.text2).lineLimit(1) }
          Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
            .foregroundStyle(Palette.text3)
        }
        .font(Typo.caption.weight(.medium))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain).help("查看输出").accessibilityIdentifier("check-run")
      if run.state == "running" {
        Button("停止") { workspace.stopChecks(run.id) }.buttonStyle(.loom(.ghost, small: true))
      } else {
        if let failure = run.failure, workspace.turns.last?.status != "running",
          !(run.note?.hasPrefix("已交给") ?? false)
        {
          Button("交给 Agent") { handBack(failure) }.buttonStyle(.loom(small: true))
            .help("把失败的命令和输出放进输入框").accessibilityIdentifier("check-hand-back")
        }
        Button(run.state == "passed" ? "重新运行" : "再试一次", action: rerun)
          .buttonStyle(.loom(.ghost, small: true))
      }
    }
    .sheet(isPresented: $open) { CheckRunSheet(workspace: workspace, run: run) }
  }

  private var title: String {
    switch run.state {
    case "running":
      let i = run.steps.firstIndex { $0.state == "running" } ?? 0
      return "正在检查：\(run.steps[i].name)（\(i + 1)/\(run.steps.count)）"
    case "passed":
      return "检查通过 · \(run.steps.count) 项 · \(CheckRunSheet.time((run.finished ?? run.started) - run.started))"
    case "failed": return "检查失败：\(run.failure?.name ?? "")"
    default: return "检查已停止"
    }
  }
}

struct CheckIcon: View {
  let state: String
  var body: some View {
    switch state {
    case "running": ProgressView().controlSize(.mini).frame(width: 13)
    case "passed": Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success)
    case "failed", "timedOut": Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.danger)
    case "stopped": Image(systemName: "stop.circle").foregroundStyle(Palette.text2)
    default: Image(systemName: "circle.dotted").foregroundStyle(Palette.text3)
    }
  }
}

/// Every step and its output, updated while the run is going.
struct CheckRunSheet: View {
  @ObservedObject var workspace: Workspace
  @State var run: CheckRun
  @State private var chosen: Int?
  @Environment(\.dismiss) private var dismiss

  static func time(_ seconds: Double) -> String {
    seconds < 60 ? String(format: "%.1f 秒", seconds) : "\(Int(seconds) / 60) 分 \(Int(seconds) % 60) 秒"
  }
  /// The step the user picked, otherwise the one that needs attention.
  private var current: Int {
    chosen ?? run.steps.firstIndex { ["running", "failed", "timedOut", "stopped"].contains($0.state) }
      ?? max(0, run.steps.count - 1)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text("项目检查").font(Typo.heading)
        if let note = run.note { Text(note).font(Typo.caption).foregroundStyle(Palette.text2) }
        Spacer()
        if run.state == "running" {
          Button("停止") { workspace.stopChecks(run.id) }.buttonStyle(.loom(.danger))
        }
        Button("完成") { dismiss() }.buttonStyle(.loom()).keyboardShortcut(.cancelAction)
      }
      .padding(14)
      Divider()
      HStack(spacing: 0) {
        VStack(spacing: 2) {
          ForEach(Array(run.steps.enumerated()), id: \.offset) { i, step in
            Button { chosen = i } label: {
              HStack(spacing: 8) {
                CheckIcon(state: step.state)
                VStack(alignment: .leading, spacing: 1) {
                  Text(step.name).font(Typo.ui).lineLimit(1)
                  Text(detail(step)).font(Typo.caption).foregroundStyle(Palette.text3)
                }
                Spacer(minLength: 0)
              }
              .padding(8)
              .background(i == current ? Palette.hover : .clear, in: RoundedRectangle(cornerRadius: 7))
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
          Spacer()
        }
        .padding(8).frame(width: 210)
        Divider()
        GeometryReader { space in
          ScrollView {
            VStack(alignment: .leading, spacing: 10) {
              if run.steps.indices.contains(current) {
                Text("$ " + run.steps[current].command).foregroundStyle(Palette.text2)
                Text(run.steps[current].output.isEmpty ? "没有输出" : run.steps[current].output)
                  .foregroundStyle(run.steps[current].output.isEmpty ? Palette.text3 : Palette.text)
              }
            }
            .font(Typo.monoSmall).textSelection(.enabled)
            .padding(12)
            // Long output opens at its end; short output still starts at the top.
            .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: .topLeading)
          }
          .defaultScrollAnchor(.bottom)
        }
        .background(Palette.sunken)
      }
    }
    .frame(minWidth: 740, idealWidth: 860, minHeight: 420, idealHeight: 560)
    .background(Palette.surface)
    .task {
      let id = run.id
      // The list carries shortened output, so read the run once even when it has ended.
      repeat {
        if let latest = try? await workspace.background({ try $0.checkRun(id) }) { run = latest }
        guard run.state == "running" else { return }
        try? await Task.sleep(for: .milliseconds(500))
      } while !Task.isCancelled
    }
  }

  private func detail(_ step: CheckRun.Step) -> String {
    let state = [
      "waiting": "等待", "running": "运行中", "passed": "通过", "failed": "失败", "timedOut": "超时",
      "stopped": "已停止", "skipped": "未运行",
    ][step.state] ?? step.state
    return [
      state, step.state == "failed" ? step.exit.map { "退出码 \($0)" } : nil, step.seconds.map(Self.time),
    ].compactMap { $0 }.joined(separator: " · ")
  }
}

/// The project's newest run in the review panel, with run and settings buttons.
struct ProjectChecksBar: View {
  @ObservedObject var workspace: Workspace
  let handBack: (CheckRun.Step) -> Void
  @State private var run: CheckRun?
  @State private var settings = false

  var body: some View {
    HStack(spacing: 8) {
      if let run {
        CheckRunRow(workspace: workspace, run: run, handBack: handBack, rerun: start)
      } else if workspace.checkSettings?.checks.isEmpty == false {
        Button("运行检查", action: start).buttonStyle(.loom(small: true))
      }
      Button { settings = true } label: {
        if workspace.checkSettings?.checks.isEmpty == false {
          Image(systemName: "gearshape")
        } else {
          Text("设置检查…").font(Typo.caption)
        }
      }
      .buttonStyle(.loom(.ghost, small: true))
      .help("设置构建、测试等检查命令").accessibilityLabel("设置检查")
      .accessibilityIdentifier("check-settings")
    }
    .sheet(isPresented: $settings) { CheckSettingsSheet(workspace: workspace) }
    .task(id: run?.id) {
      guard let project = workspace.reviewProject else { return }
      repeat {
        if let latest = try? await workspace.background({ try $0.latestCheckRun(project: project) }),
          latest != run { run = latest }
        try? await Task.sleep(for: .milliseconds(700))
      } while !Task.isCancelled
    }
  }

  private func start() {
    Task {
      if let started = await workspace.startChecks(turn: workspace.turns.last?.id) { run = started }
    }
  }
}
