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

/// Totals for the whole conversation, shown in its header.
struct UsageSummary: View {
  let turns: [Turn]
  var earlier: TurnMetrics? = nil
  var body: some View {
    let measured = [earlier].compactMap { $0 } + turns.compactMap(\.metrics)
    let usage = measured.map(\.usage).reduce(TurnUsage(), +)
    let seconds = measured.compactMap(\.duration).reduce(0, +)
    let latest = measured.last { $0.usage.context != nil && $0.usage.contextWindow != nil }?.usage
    if !measured.isEmpty {
      HStack(spacing: 6) {
        if let latest, let used = latest.context, let window = latest.contextWindow, window > 0 {
          ContextMeter(used: used, window: window)
        }
        let tokens = (usage.input ?? 0) + (usage.output ?? 0)
        if tokens > 0 {
          MetaChip(text: TurnUsage.count(tokens) + " tokens", symbol: "number")
            .help(usage.summary)
        }
        if let cost = usage.costMicros, cost > 0 {
          MetaChip(text: TurnUsage.cost(cost), symbol: "dollarsign")
        }
        if seconds > 0 { MetaChip(text: TurnMetrics.duration(seconds), symbol: "clock") }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("usage-summary")
    }
  }
}

/// How full the agent's context window was at the last model request.
struct ContextMeter: View {
  let used: Int
  let window: Int
  var body: some View {
    let share = min(1, Double(used) / Double(window))
    let tint =
      share > 0.85 ? Palette.danger : share > 0.6 ? Palette.warning : Palette.text2
    HStack(spacing: 5) {
      Capsule().fill(Palette.text2.opacity(0.15))
        .frame(width: 36, height: 4)
        .overlay(alignment: .leading) {
          Capsule().fill(tint).frame(width: max(2, 36 * share), height: 4)
        }
      Text("\(Int((share * 100).rounded()))%").monospacedDigit()
    }
    .font(Typo.caption)
    .foregroundStyle(tint)
    .padding(.horizontal, 7)
    .frame(height: 20)
    .background(Palette.text2.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
    .help("上下文 \(TurnUsage.count(used)) / \(TurnUsage.count(window))")
    .accessibilityLabel("上下文已用 \(Int((share * 100).rounded()))%")
  }
}
