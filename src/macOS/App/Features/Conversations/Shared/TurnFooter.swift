import LoomCore
import SwiftUI

/// Footer under a finished turn: status, usage, copy and retry.

/// Status, detail, retry and copy for a turn.
struct TurnFooter: View {
  /// loomd records outcomes in English for the CLI and logs; the app shows them in Chinese.
  static func detail(_ text: String) -> String {
    [
      "Stopped by user": "已由你停止", "Agent cancelled the turn": "Agent 取消了这一回合",
      "Run timed out": "运行超时", "Agent disconnected before completion": "Agent 在完成前断开了连接",
      "Agent ended with an unresolved approval": "Agent 结束时仍有未处理的审批",
      "Agent returned an empty answer": "Agent 没有返回内容",
      "Answer exceeded output budget": "回答超出了输出上限",
      "Host exited before completion": "后台服务退出，这一回合被中断",
      "Tool event budget exceeded": "工具调用次数超出上限",
    ][text] ?? text
  }
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let isLast: Bool
  /// Older turns keep usage out of sight until the pointer is over them.
  var showsUsage = true
  /// False while the turn already shows a live "thinking" or "waiting" line.
  var showsRunning = true
  @State private var copied = false
  var body: some View {
    let failure = turn.status == "failed" ? turn.errorKind : nil
    let showStatus = turn.status == "running" ? showsRunning : turn.status != "completed" && failure == nil
    let ended = isLast && turn.status != "running" && turn.status != "completed"
    let chat = workspace.kind == .chat
    let retry = ended && (chat ? workspace.chatRetrySupported : failure == nil)
    if let failure {
      FailureCard(workspace: workspace, turn: turn, kind: failure, canRetry: ended && !chat)
    }
    HStack(spacing: 8) {
      if showStatus { TurnStatusBadge(status: turn.status) }
      if failure == nil, !turn.detail.isEmpty {
        Text(Self.detail(turn.detail)).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(2)
          .textSelection(.enabled)
      }
      if retry && !chat {
        Button {
          workspace.send(retry: turn)
        } label: {
          Label("重试", systemImage: "arrow.clockwise")
        }.buttonStyle(.loom(small: true))
      }
      if turn.status != "running", let line = turn.metrics?.summary, !line.isEmpty {
        Text(line)
          .font(Typo.caption)
          .foregroundStyle(showsUsage ? Palette.text3 : .clear)
          .monospacedDigit()
          .lineLimit(1)
          .help(turn.metrics?.usage.context.map { "上下文 " + TurnUsage.count($0) } ?? "")
          .accessibilityIdentifier("turn-usage")
      }
      Spacer(minLength: 0)
      if !turn.answer.isEmpty && !chat && turn.status != "running" {
        Button { workspace.exportReport(turn) } label: { Image(systemName: "square.and.arrow.down") }
          .buttonStyle(IconButtonStyle(size: 22))
          .help("存为 Markdown 文件")
          .accessibilityLabel("存为 Markdown 文件")
          .accessibilityIdentifier("report-export")
      }
      if !turn.answer.isEmpty {
        Button {
          copyToPasteboard(turn.answer)
          copied = true
          Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
          }
        } label: {
          Image(systemName: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(IconButtonStyle(size: 22))
        .help(chat ? "复制" : "复制报告全文")
        .accessibilityLabel("复制回答")
      }
    }
    if chat && ended {
      VStack(alignment: .leading, spacing: 6) {
        if retry {
          Text("上次可能已修改文件。重试权限 · \(workspace.access(for: workspace.activeAgent).title)")
            .font(Typo.caption).foregroundStyle(Palette.text2)
        }
        HStack {
          if retry {
            Button { workspace.send(retry: turn) } label: {
              Label(workspace.pendingModel == nil ? "重试" : "换模型重试", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.loom(small: true))
            .accessibilityIdentifier("turn-retry")
            .disabled(workspace.selectedAgent?.available != true)
          }
          InsertDraftButton(workspace: workspace, text: turn.question)
        }
        .disabled(workspace.selected.map(workspace.active.contains) == true)
      }
    }
  }
}

/// Turn status shown under each answer. Completed turns stay quiet.
struct TurnStatusBadge: View {
  let status: String
  @Environment(\.agentSkin) private var skin
  var body: some View {
    HStack(spacing: 5) {
      if status == "running" {
        RunningDots(tint: color, size: 3.5)
      } else {
        Circle().fill(color).frame(width: 6, height: 6)
      }
      Text(label)
    }
    .font(Typo.caption.weight(.medium))
    .foregroundStyle(color)
    .padding(.horizontal, 8)
    .frame(height: 20)
    .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
  }
  private var label: String {
    [
      "running": "运行中", "completed": "已完成", "failed": "失败", "cancelled": "已停止",
      "timeout": "已超时", "interrupted": "已中断",
    ][status] ?? status
  }
  private var color: Color {
    switch status {
    case "running": skin.primary
    case "completed": Palette.success
    case "cancelled": Palette.text2
    case "interrupted", "timeout": Palette.warning
    default: Palette.danger
    }
  }
}
