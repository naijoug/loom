import AppKit
import LoomCore
import SwiftUI

/// Agent settings as a page of the main window. Editors and confirmations open
/// inline in the row they belong to.
struct SettingsPage: View {
  @ObservedObject var workspace: Workspace
  @State private var addingACP = false
  var body: some View {
    VStack(spacing: 0) {
      PageHeader(workspace: workspace, title: "设置") {
        Text("本机 Agent · 桌面与命令行共享").font(Typo.caption).foregroundStyle(Palette.text3)
      } actions: {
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
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if let warning = workspace.environmentWarning {
            NoticeBanner(text: warning, symbol: "info.circle.fill", tint: Palette.accent)
          }
          if addingACP {
            ACPRegistrationCard(workspace: workspace) {
              withAnimation(.snappy(duration: 0.2)) { addingACP = false }
            }
          }
          SectionLabel(text: "AGENT")
            .padding(.leading, 4)
            .padding(.top, 4)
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
            Text("打开开关即可在 Chat、Research 和终端中使用。排查启动问题时，可在终端运行 loom agent list。")
          }
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .padding(.leading, 4)
          ProviderSettings(workspace: workspace)
          NotificationSettings()
          RuntimeSettings(workspace: workspace)
        }
        .frame(maxWidth: Theme.readingWidth)
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
      }
    }
    .background(Palette.canvas)
    .onAppear { workspace.refreshAgents() }
  }
}
