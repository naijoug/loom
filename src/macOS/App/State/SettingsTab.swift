import Foundation

/// Pages of the settings screen, in sidebar order.

/// Tabs of the Settings page.
enum SettingsTab: String, CaseIterable, Hashable {
  case agents, providers, bot, appearance, notifications, general
  var title: String {
    switch self {
    case .agents: "Agent"
    case .providers: "模型服务商"
    case .bot: "Bot"
    case .appearance: "外观"
    case .notifications: "通知"
    case .general: "通用"
    }
  }
  var symbol: String {
    switch self {
    case .agents: "cpu"
    case .providers: "key.horizontal"
    case .bot: "sparkles"
    case .appearance: "paintbrush"
    case .notifications: "bell"
    case .general: "gearshape"
    }
  }
}
