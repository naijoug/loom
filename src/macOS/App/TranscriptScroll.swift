import LoomCore
import SwiftUI

/// Content and viewport measurements from the same layout pass.
struct TranscriptPosition: Equatable {
  let height: CGFloat
  let viewport: CGRect

  func followsBottom(after previous: Self?, following: Bool) -> Bool {
    let gap = height - viewport.maxY
    if gap <= 48 { return true }
    // Growing answers and a shrinking viewport can both increase the gap
    // without the reader having scrolled up.
    guard let previous, previous.viewport.size == viewport.size else { return following }
    return following && viewport.minY >= previous.viewport.minY
  }
}

/// Shared by Chat and Research. Scroll only after layout, including when
/// tools, usage or a failure card change the height of the last turn.
struct ScrollToBottom<Content: View>: View {
  @ObservedObject var workspace: Workspace
  @ViewBuilder var content: () -> Content
  @State private var following = true
  @State private var position: TranscriptPosition?

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(spacing: 0) {
          content()
          Color.clear.frame(height: 1).id("bottom")
        }
        .onGeometryChange(for: TranscriptPosition?.self) { geometry in
          geometry.bounds(of: .scrollView).map {
            TranscriptPosition(height: geometry.size.height, viewport: $0)
          }
        } action: { current in
          guard let current else { return }
          let previous = position
          position = current
          following = current.followsBottom(after: previous, following: following)
          let resized = previous?.height != current.height || previous?.viewport.size != current.viewport.size
          if following && resized {
            proxy.scrollTo("bottom", anchor: .bottom)
          }
        }
      }
      .onChange(of: workspace.timelines.first?.turn.id) { old, new in
        if let old, new != old, workspace.timelines.contains(where: { $0.turn.id == old }) {
          following = false
          proxy.scrollTo(old, anchor: .top)
        } else if old == nil && new != nil {
          jumpToLatest(proxy)
        }
      }
      .onChange(of: workspace.selected, initial: true) { old, new in
        if old != new { position = nil }
        jumpToLatest(proxy)
      }
      .onChange(of: workspace.selected.map { workspace.active.contains($0) } ?? false) { _, sending in
        if sending { jumpToLatest(proxy) }
      }
      .overlay(alignment: .bottom) {
        if !following {
          Button {
            jumpToLatest(proxy)
          } label: {
            Label(workspace.turns.last?.status == "failed" ? "本轮失败，回到最新" : "回到最新",
                  systemImage: "arrow.down")
          }
          .buttonStyle(.loom())
          .accessibilityIdentifier("jump-to-latest")
          .padding(.bottom, 12)
        }
      }
    }
  }

  private func jumpToLatest(_ proxy: ScrollViewProxy) {
    following = true
    proxy.scrollTo("bottom", anchor: .bottom)
  }
}
