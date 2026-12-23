import LoomCore
import SwiftUI

/// The line under a turn that changed files: what it changed, and whether the project's checks
/// pass with it.
struct TurnReviewRow: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let summary: ChangeSummary
  @State private var open = false
  @State private var settings = false

  private var run: CheckRun? { workspace.checkRuns.last { $0.turn == turn.id } }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        if summary.files == 0 {
          Label("未改动文件", systemImage: "doc").font(Typo.caption).foregroundStyle(Palette.text3)
        } else {
          Button { open = true } label: { changes }
            .buttonStyle(.plain)
            .accessibilityIdentifier("turn-changes")
          if run == nil, turn.id == workspace.turns.last?.id, turn.status != "running",
            workspace.checksSupported, workspace.reviewProject != nil, let current = workspace.checkSettings
          {
            Button(current.checks.isEmpty ? "设置检查…" : "运行检查") {
              if current.checks.isEmpty {
                settings = true
              } else {
                Task { await workspace.startChecks(turn: turn.id) }
              }
            }
            .buttonStyle(.loom(.ghost, small: true))
            .help("运行这个项目的构建和测试命令，确认改动没有破坏它")
            .accessibilityIdentifier("run-checks")
          }
        }
        if summary.overlap {
          Label("同期有其他回合在此项目运行，可能包含它的改动", systemImage: "exclamationmark.triangle")
            .font(Typo.caption).foregroundStyle(Palette.warning).lineLimit(1)
        }
      }
      if let run {
        CheckRunRow(workspace: workspace, run: run) { workspace.handToAgent($0) } rerun: {
          Task { await workspace.startChecks(turn: turn.id) }
        }
      }
    }
    .sheet(isPresented: $open) { ChangesPanel(workspace: workspace, turn: turn) }
    .sheet(isPresented: $settings) { CheckSettingsSheet(workspace: workspace) }
  }

  private var changes: some View {
    let undone = summary.undone ?? 0
    return HStack(spacing: 6) {
      Image(systemName: undone > 0 ? "arrow.uturn.backward" : "doc.badge.ellipsis").font(.system(size: 11))
      Text("改动 \(summary.files) 个文件")
      Text("+\(summary.additions)").foregroundStyle(Palette.success).monospacedDigit()
      Text("−\(summary.deletions)").foregroundStyle(Palette.danger).monospacedDigit()
      if undone > 0 {
        Text(undone >= summary.files ? "已撤销" : "已撤销 \(undone) 个").foregroundStyle(Palette.text2)
      }
      Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
        .foregroundStyle(Palette.text3)
    }
    .font(Typo.caption.weight(.medium))
    .foregroundStyle(Palette.text)
    .padding(.horizontal, 10).frame(height: 26)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 7))
    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.line))
    .contentShape(Rectangle())
  }
}

/// Opens the project's uncommitted changes from the conversation header.
struct ProjectChangesButton: View {
  @ObservedObject var workspace: Workspace
  @State private var open = false
  var body: some View {
    if workspace.projectChangesSupported, workspace.reviewProject != nil {
      Button { open = true } label: { Image(systemName: "plus.forwardslash.minus") }
        .buttonStyle(.icon)
        .help("未提交的改动、提交和检查")
        .accessibilityLabel("未提交的改动")
        .accessibilityIdentifier("project-changes")
        .sheet(isPresented: $open) { ChangesPanel(workspace: workspace, turn: nil) }
    }
  }
}
