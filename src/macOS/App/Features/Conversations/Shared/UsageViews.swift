import LoomCore
import SwiftUI

/// What the failure card offers for each kind of error.
enum ErrorFix { case login, settings, retry }

extension ErrorKind {
  var title: String {
    switch self {
    case .notLoggedIn: return "Agent 未登录"
    case .auth: return "认证或访问失败"
    case .quota: return "额度或速率已达上限"
    case .network: return "连接不可用"
    case .missingCLI: return "找不到 Agent 程序"
    case .outdatedCLI: return "Agent 版本不受支持"
    case .model: return "模型不可用"
    case .emptyAnswer: return "Agent 没有返回内容"
    case .agent: return "Agent 报告错误"
    }
  }
  var hint: String {
    switch self {
    case .notLoggedIn: return "在终端完成登录后再试。"
    case .auth: return "检查登录状态、API Key 或代理设置。"
    case .quota: return "稍后再试，或更换模型与账号。"
    case .network: return "检查网络或代理后重试。"
    case .missingCLI: return "在设置中选择 Agent 程序。"
    case .outdatedCLI: return "升级 Agent 命令行后重新检测。"
    case .model: return "请检查模型名称和账号访问权限。"
    case .emptyAnswer, .agent: return "可以重试这一轮。"
    }
  }
  var symbol: String {
    switch self {
    case .notLoggedIn, .auth: return "person.crop.circle.badge.exclamationmark"
    case .quota: return "gauge.with.dots.needle.100percent"
    case .network: return "wifi.exclamationmark"
    case .missingCLI, .outdatedCLI: return "shippingbox"
    case .model: return "cpu"
    case .emptyAnswer, .agent: return "exclamationmark.triangle"
    }
  }
  var fix: ErrorFix {
    switch self {
    case .notLoggedIn: return .login
    case .auth, .model, .missingCLI, .outdatedCLI: return .settings
    default: return .retry
    }
  }
}

/// Failed turn: a plain title, the agent's own words and the one action that helps.
struct FailureCard: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let kind: ErrorKind
  let canRetry: Bool
  private var agent: Agent { workspace.item?.agent ?? workspace.agent }
  private var canChangeModel: Bool {
    kind == .model && workspace.canPickChatModel && workspace.turns.last?.id == turn.id
  }
  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: kind.symbol)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Palette.danger)
        .frame(width: 26, height: 26)
        .background(Palette.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
      VStack(alignment: .leading, spacing: 3) {
        Text(kind.title).font(Typo.uiMedium).foregroundStyle(Palette.text)
        let hint = canChangeModel ? "选择其他模型后可以重试，原记录会保留。" : kind.hint
        Text(turn.detail.isEmpty ? hint : turn.detail + " · " + hint)
          .font(Typo.caption)
          .foregroundStyle(Palette.text2)
          .lineLimit(3)
          .textSelection(.enabled)
      }
      Spacer(minLength: 8)
      if canChangeModel { ModelChoice(workspace: workspace, recovery: true) } else { action }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.danger.opacity(0.05), in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(
        Palette.danger.opacity(0.18), lineWidth: 1)
    )
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("failure-card")
  }

  @ViewBuilder private var action: some View {
    switch kind.fix {
    case .login:
      Button {
        workspace.loginAgent = agent
        workspace.page = .terminals
      } label: {
        Label("去登录", systemImage: "terminal")
      }
      .buttonStyle(.loom(.primary, small: true))
      .help("在终端运行 \(agent.name) 的登录命令")
    case .settings:
      Button {
        workspace.checkAgent = agent
        workspace.openSettings(.agents)
      } label: {
        Label("检查设置", systemImage: "stethoscope")
      }
      .buttonStyle(.loom(small: true))
      .help("打开设置并检测 \(agent.name)")
    case .retry:
      if canRetry {
        Button {
          workspace.send(retry: turn)
        } label: {
          Label("重试", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.loom(small: true))
      }
    }
  }
}

/// Totals for the whole conversation: a header button showing how full the context is, with the
/// token, cost and time details in a panel.
struct UsageSummary: View {
  let turns: [Turn]
  var earlier: TurnMetrics? = nil
  @State private var open = false

  var body: some View {
    let measured = [earlier].compactMap { $0 } + turns.compactMap(\.metrics)
    let latest = measured.last { $0.usage.context != nil && $0.usage.contextWindow != nil }?.usage
    let share = latest.flatMap { u in
      u.context.flatMap { used in u.contextWindow.flatMap { $0 > 0 ? min(1, Double(used) / Double($0)) : nil } }
    }
    if !measured.isEmpty {
      Button { open.toggle() } label: {
        HStack(spacing: 6) {
          if let share { ContextRing(share: share) } else { Image(systemName: "gauge.with.dots.needle.33percent") }
          Text(share.map { "\(Int(($0 * 100).rounded()))%" } ?? "用量").monospacedDigit()
        }
      }
      .buttonStyle(.loom(.ghost, small: true))
      .help("上下文与用量")
      .accessibilityLabel(share.map { "用量，上下文已用 \(Int(($0 * 100).rounded()))%" } ?? "用量")
      .accessibilityIdentifier("usage-summary")
      .popover(isPresented: $open, arrowEdge: .bottom) {
        details(measured, latest: latest, share: share).popoverSurface()
      }
    }
  }

  private func details(_ measured: [TurnMetrics], latest: TurnUsage?, share: Double?) -> some View {
    let usage = measured.map(\.usage).reduce(TurnUsage(), +)
    let seconds = measured.compactMap(\.duration).reduce(0, +)
    return VStack(alignment: .leading, spacing: 8) {
      Text("这个对话的用量").font(Typo.uiMedium)
      if let share, let used = latest?.context, let window = latest?.contextWindow {
        VStack(alignment: .leading, spacing: 5) {
          row("上下文", "\(TurnUsage.count(used)) / \(TurnUsage.count(window))")
          Capsule().fill(Palette.text2.opacity(0.15)).frame(height: 5)
            .overlay(alignment: .leading) {
              GeometryReader { geo in
                Capsule().fill(ContextRing.tint(share)).frame(width: max(4, geo.size.width * share))
              }
            }
          if share > 0.85 {
            Text("上下文快满了，较早的内容可能被压缩。换一个新对话会更稳。")
              .font(Typo.caption).foregroundStyle(Palette.text2)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .padding(.bottom, 4)
      }
      if let input = usage.input { row("输入", TurnUsage.count(input)) }
      if let cached = usage.cached, cached > 0 { row("其中缓存", TurnUsage.count(cached)) }
      if let output = usage.output { row("输出", TurnUsage.count(output)) }
      if let reasoning = usage.reasoning, reasoning > 0 { row("其中推理", TurnUsage.count(reasoning)) }
      if let cost = usage.costMicros, cost > 0 { row("费用", TurnUsage.cost(cost)) }
      if seconds > 0 { row("运行时间", TurnMetrics.duration(seconds)) }
    }
    .padding(14)
    .frame(width: 260)
  }

  private func row(_ name: String, _ value: String) -> some View {
    HStack {
      Text(name).foregroundStyle(Palette.text2)
      Spacer()
      Text(value).monospacedDigit().foregroundStyle(Palette.text).textSelection(.enabled)
    }
    .font(Typo.caption)
  }
}

/// How full the agent's context window was at the last model request.
private struct ContextRing: View {
  let share: Double
  static func tint(_ share: Double) -> Color {
    share > 0.85 ? Palette.danger : share > 0.6 ? Palette.warning : Palette.accent
  }
  var body: some View {
    Circle().stroke(Palette.text2.opacity(0.2), lineWidth: 2.5)
      .overlay {
        Circle().trim(from: 0, to: max(0.03, share))
          .stroke(Self.tint(share), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
          .rotationEffect(.degrees(-90))
      }
      .frame(width: 12, height: 12)
  }
}
