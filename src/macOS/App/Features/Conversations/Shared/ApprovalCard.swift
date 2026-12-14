import LoomCore
import SwiftUI

/// Inline card that lets the user allow or deny a pending tool approval.

/// Pending tool approval in the chat that owns it.
struct ApprovalCard: View {
  @ObservedObject var workspace: Workspace
  let request: PermissionRequest
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        Image(systemName: "hand.raised.fill")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Palette.warning)
          .frame(width: 28, height: 28)
          .background(Palette.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
        VStack(alignment: .leading, spacing: 4) {
          Text("\(request.agent.name) 请求执行 \(request.tool)").font(Typo.uiMedium)
          if workspace.currentApprovals.count > 1 {
            Text("另有 \(workspace.currentApprovals.count - 1) 项等待审批").font(Typo.caption)
          }
          Text(
            workspace.items.first(where: { $0.id == request.conversation })?.title
              ?? request.conversation
          )
          .font(Typo.caption)
          .foregroundStyle(Palette.text2)
          .lineLimit(1)
        }
        Spacer(minLength: 0)
      }
      ScrollView([.vertical, .horizontal]) {
        Text(request.detail)
          .font(Typo.mono)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .topLeading)
          .padding(10)
      }
      .frame(maxHeight: 140)
      .fixedSize(horizontal: false, vertical: true)
      .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
      HStack(spacing: 8) {
        Button("停止回合") { workspace.stop(request.runID) }.buttonStyle(.loom(.danger))
        Spacer()
        Button("拒绝") { workspace.answer(request, allow: false) }
          .buttonStyle(.loom())
          .accessibilityIdentifier("approval-deny")
        Button("仅允许这一次") { workspace.answer(request, allow: true) }
          .buttonStyle(.loom(.primary))
          .accessibilityIdentifier("approval-allow")
      }
    }
    .padding(14)
    .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.warning.opacity(0.45), lineWidth: 1))
    .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
  }
}
