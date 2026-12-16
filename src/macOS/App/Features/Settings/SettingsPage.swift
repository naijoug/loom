import AppKit
import LoomCore
import SwiftUI

/// Settings as a page of the main window. The sidebar lists the tabs (Agent, model providers, Bot,
/// notifications, general); this page shows the chosen one. Editors and confirmations open inline.
struct SettingsPage: View {
  @ObservedObject var workspace: Workspace
  @State private var addingACP = false

  var body: some View {
    VStack(spacing: 0) {
      PageHeader(workspace: workspace, title: workspace.settingsTab.title) {
        Text(subtitle).font(Typo.caption).foregroundStyle(Palette.text3)
      } actions: {
        if workspace.settingsTab == .agents {
          Button {
            workspace.hydrateEnvironment(refresh: true)
          } label: {
            Label("重新检测", systemImage: "arrow.clockwise")
          }
          .buttonStyle(.loom(.ghost, small: true))
          Button {
            withAnimation(.snappy(duration: 0.2)) { addingACP = true }
          } label: {
            Label("添加 ACP Agent", systemImage: "plus")
          }
          .buttonStyle(.loom(.primary, small: true))
          .disabled(addingACP)
          .accessibilityIdentifier("add-acp")
        }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 14) { content }
          .frame(maxWidth: Theme.readingWidth)
          .padding(.horizontal, 28)
          .padding(.vertical, 24)
          .frame(maxWidth: .infinity)
      }
    }
    .background(Palette.canvas)
    .onAppear { workspace.refreshAgents() }
  }

  private var subtitle: String {
    switch workspace.settingsTab {
    case .agents: "本机 Agent 与 Loom Agent · 桌面与命令行共享"
    case .providers: "Loom Agent 直接调用的模型 API"
    case .bot: "常驻助理的引擎、记忆与定时任务"
    case .appearance: "界面与代码字体、字号"
    case .notifications: "审批、完成与失败的提醒"
    case .general: "版本、后台服务与命令行工具"
    }
  }

  @ViewBuilder private var content: some View {
    switch workspace.settingsTab {
    case .agents: agents
    case .providers: ProviderSettings(workspace: workspace)
    case .bot: BotSettingsTab(workspace: workspace)
    case .appearance: AppearanceSettings()
    case .notifications: NotificationSettings()
    case .general: RuntimeSettings(workspace: workspace)
    }
  }

  @ViewBuilder private var agents: some View {
    if let warning = workspace.environmentWarning {
      NoticeBanner(text: warning, symbol: "info.circle.fill", tint: Palette.accent)
    }
    if addingACP {
      ACPRegistrationCard(workspace: workspace) {
        withAnimation(.snappy(duration: 0.2)) { addingACP = false }
      }
    }
    VStack(spacing: 0) {
      ForEach(Array(workspace.localAgents.enumerated()), id: \.element.id) { index, settings in
        if index > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 64) }
        LocalAgentRow(workspace: workspace, settings: settings)
      }
      if workspace.localAgents.isEmpty {
        HStack(spacing: 8) {
          ProgressView().controlSize(.small)
          Text("正在检测本机 Agent…").font(Typo.ui).foregroundStyle(Palette.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
      }
    }
    .card()
    HStack(spacing: 6) {
      Image(systemName: "lightbulb")
      Text("打开开关即可在 Chat、Research 和终端中使用。Loom Agent 的模型在「模型服务商」里配置。排查启动问题时，可在终端运行 loom agent list。")
    }
    .font(Typo.caption)
    .foregroundStyle(Palette.text3)
    .padding(.leading, 4)
  }
}

/// The Bot tab: who the bot is and runs on, what it remembers, and what it does on a schedule.
private struct BotSettingsTab: View {
  @ObservedObject var workspace: Workspace

  var body: some View {
    if let bot = workspace.bots.first {
      HStack {
        SectionLabel(text: "BOT · " + bot.name.uppercased())
        Spacer()
        Button {
          workspace.openBot(bot.id)
        } label: {
          Label("打开对话", systemImage: "bubble.left.and.text.bubble.right")
        }
        .buttonStyle(.loom(.primary, small: true))
        .accessibilityIdentifier("settings-open-bot")
      }
      .padding(.leading, 4)
      BotSettingsPanel(workspace: workspace, bot: bot, inline: true) {}
        .card()
        .id(bot.id + bot.agent.rawValue + (bot.model ?? ""))
      SectionLabel(text: "记忆").padding(.leading, 4).padding(.top, 8)
      BotMemoryPanel(workspace: workspace, bot: bot, width: nil).card()
      SectionLabel(text: "定时任务").padding(.leading, 4).padding(.top, 8)
      BotTasksPanel(workspace: workspace, bot: bot, width: nil).card()
    } else {
      Text("后台服务版本过旧，不支持 Loom Bot。请在「通用」里重启后台服务。")
        .font(Typo.ui).foregroundStyle(Palette.text2)
    }
  }
}
