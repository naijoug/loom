import LoomCore
import SwiftUI

/// Compact link that jumps to a waiting approval; used by Chat and the terminal page.

/// A request from another chat is actionable only after navigating to its source.
struct ApprovalLink: View {
  @ObservedObject var workspace: Workspace
  let request: PermissionRequest
  var body: some View {
    Button {
      workspace.open(request.conversation, kind: .chat)
    } label: {
      let title = workspace.statuses[request.conversation]?.title.nilIfEmpty ?? request.agent.name
      Label("前往审批 · \(title)", systemImage: "hand.raised").lineLimit(1)
    }
    .buttonStyle(.loom(small: true))
    .accessibilityIdentifier("approval-open")
  }
}
