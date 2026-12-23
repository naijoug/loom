import LoomCore
import SwiftUI

/// Files a writable turn changed, from loomd's private before/after snapshots. Read-only:
/// the panel lists the files and shows each one's diff, and nothing is restored from here.

/// "改动 3 个文件 +12 −4" under a turn; opens the changes panel.
struct TurnChangesRow: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let summary: ChangeSummary
  @State private var open = false

  var body: some View {
    HStack(spacing: 8) {
      if summary.files == 0 {
        Label("未改动文件", systemImage: "doc").font(Typo.caption).foregroundStyle(Palette.text3)
      } else {
        Button { open = true } label: {
          HStack(spacing: 6) {
            Image(systemName: "doc.badge.ellipsis").font(.system(size: 11))
            Text("改动 \(summary.files) 个文件")
            Text("+\(summary.additions)").foregroundStyle(Palette.success).monospacedDigit()
            Text("−\(summary.deletions)").foregroundStyle(Palette.danger).monospacedDigit()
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
        .buttonStyle(.plain)
        .accessibilityIdentifier("turn-changes")
      }
      if summary.overlap {
        Label("同期有其他回合在此项目运行，可能包含它的改动", systemImage: "exclamationmark.triangle")
          .font(Typo.caption).foregroundStyle(Palette.warning).lineLimit(1)
      }
    }
    .sheet(isPresented: $open) {
      TurnChangesPanel(workspace: workspace, turn: turn, summary: summary)
    }
  }
}

struct TurnChangesPanel: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  let summary: ChangeSummary
  @Environment(\.dismiss) private var dismiss
  @State private var files = [FileChange]()
  @State private var selected: String?
  @State private var patch: String?
  @State private var tooLarge = false
  @State private var failure: String?
  @State private var loading = true

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          Text("本回合改动").font(Typo.heading)
          Text(turn.question).font(Typo.caption).foregroundStyle(Palette.text2).lineLimit(1)
        }
        Spacer()
        Text("\(summary.files) 个文件").foregroundStyle(Palette.text2)
        Text("+\(summary.additions)").foregroundStyle(Palette.success)
        Text("−\(summary.deletions)").foregroundStyle(Palette.danger)
        Button("完成") { dismiss() }.buttonStyle(.loom()).keyboardShortcut(.cancelAction)
      }
      .font(Typo.caption.weight(.medium)).monospacedDigit()
      .padding(14)
      Divider()
      HStack(spacing: 0) {
        List(files, selection: $selected) { file in
          HStack(spacing: 6) {
            Text(file.status.badge).font(Typo.monoSmall.weight(.bold))
              .foregroundStyle(file.status.color).frame(width: 14)
            Text(file.path).font(Typo.monoSmall).lineLimit(1).truncationMode(.head)
            Spacer(minLength: 4)
            if let added = file.additions, let removed = file.deletions {
              Text("+\(added) −\(removed)").font(Typo.caption).foregroundStyle(Palette.text3)
                .monospacedDigit()
            } else {
              Text("二进制").font(Typo.caption).foregroundStyle(Palette.text3)
            }
          }
          .tag(file.path)
          .help(file.path)
        }
        .listStyle(.sidebar)
        .frame(width: 280)
        Divider()
        ScrollView {
          Group {
            if let failure {
              Text(failure).foregroundStyle(Palette.text2)
            } else if tooLarge {
              Text("这个文件的差异超过 512 KB，不在此显示。").foregroundStyle(Palette.text2)
            } else if let patch, patch.isEmpty {
              Text("二进制文件或仅权限变化，没有文本差异。").foregroundStyle(Palette.text2)
            } else if let patch {
              DiffView(patch: patch)
            } else if loading {
              RunningDots(size: 4)
            }
          }
          .font(Typo.caption)
          .frame(maxWidth: .infinity, alignment: .topLeading)
          .padding(selected == nil || patch?.isEmpty != false ? 14 : 0)
        }
        .background(Palette.sunken)
      }
      Divider()
      Text("Loom 在回合开始和结束时对项目做私有快照，只读取你的 Git 仓库，不写入它。改动包括这段时间内项目中的所有变化。")
        .font(Typo.caption).foregroundStyle(Palette.text3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 8)
    }
    .frame(minWidth: 820, idealWidth: 960, minHeight: 520, idealHeight: 640)
    .background(Palette.surface)
    .task { await load(path: nil) }
    .onChange(of: selected) { _, path in
      guard let path else { return }
      Task { await load(path: path) }
    }
  }

  private func load(path: String?) async {
    guard let db = workspace.db else { return }
    let id = turn.id
    loading = true
    patch = nil
    tooLarge = false
    do {
      let result = try await Task.detached { try db.changes(id, path: path) }.value
      guard path == selected else { return }
      failure = nil
      if path == nil {
        files = result.files
        selected = result.files.first?.path
      } else {
        patch = result.patch ?? ""
        tooLarge = result.tooLarge
      }
    } catch {
      failure = error.localizedDescription
    }
    loading = false
  }
}

extension String {
  fileprivate var badge: String {
    ["added": "A", "deleted": "D", "typeChanged": "T"][self] ?? "M"
  }
  fileprivate var color: Color {
    switch self {
    case "added": Palette.success
    case "deleted": Palette.danger
    default: Palette.warning
    }
  }
}
