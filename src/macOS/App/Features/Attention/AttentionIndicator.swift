import AppKit
import LoomCore
import SwiftUI
import UserNotifications

/// Dot or motion that shows a conversation's attention state in lists.

/// The dot or motion a sidebar row or menu row shows for a conversation's state.
struct AttentionIndicator: View {
  let attention: Attention
  var tint: Color = Palette.accent
  var body: some View {
    Group {
      switch attention {
      case .approval:
        Image(systemName: "hand.raised.fill").font(.system(size: 9.5, weight: .semibold))
          .foregroundStyle(Palette.warning)
      case .failed:
        Image(systemName: "exclamationmark.circle.fill").font(.system(size: 10.5))
          .foregroundStyle(Palette.danger)
      case .running: RunningDots(tint: tint, size: 3.5)
      case .unread: Circle().fill(Palette.accent).frame(width: 7, height: 7)
      case .idle: EmptyView()
      }
    }
    .accessibilityLabel(attention.label)
  }
}

extension Attention {
  var label: String {
    switch self {
    case .approval: return "等待审批"
    case .failed: return "失败"
    case .running: return "运行中"
    case .unread: return "未读"
    case .idle: return ""
    }
  }
}
