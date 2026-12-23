import LoomCore
import SwiftUI

/// Content and viewport measurements from the same layout pass.
struct TranscriptPosition: Equatable {
  let height: CGFloat
  let viewport: CGRect

  var metrics: TranscriptMetrics {
    TranscriptMetrics(
      contentHeight: Double(height),
      viewportMinY: Double(viewport.minY),
      viewportWidth: Double(viewport.width),
      viewportHeight: Double(viewport.height))
  }

  func followsBottom(after previous: Self?, following: Bool) -> Bool {
    metrics.followsBottom(after: previous?.metrics, following: following)
  }
}

struct TranscriptTurnBounds: Equatable {
  let minY: Double
  let maxY: Double
}

private struct VisibleTurnFramesKey: PreferenceKey {
  static var defaultValue: [String: TranscriptTurnBounds] = [:]
  static func reduce(
    value: inout [String: TranscriptTurnBounds],
    nextValue: () -> [String: TranscriptTurnBounds]
  ) {
    value.merge(nextValue(), uniquingKeysWith: { _, rhs in rhs })
  }
}

extension View {
  /// Reports this turn's vertical bounds within the enclosing scroll view so
  /// reading anchors survive session switches and `loadOlder()` prepends.
  /// `revealed` tints the turn for a moment after a search result opened it.
  func trackTranscriptTurn(_ id: String, revealed: Bool = false) -> some View {
    background {
      RoundedRectangle(cornerRadius: Theme.cardCorner)
        .fill(Palette.accentSoft)
        .padding(-10)
        .opacity(revealed ? 1 : 0)
        .animation(.easeOut(duration: 0.4), value: revealed)
    }
    .background {
      GeometryReader { proxy in
        let frame = proxy.frame(in: .scrollView)
        Color.clear.preference(
          key: VisibleTurnFramesKey.self,
          value: [id: TranscriptTurnBounds(minY: frame.minY, maxY: frame.maxY)])
      }
    }
  }
}

/// Shared by Chat and Research. Remembers per-session reading anchors across
/// switches, stabilizes viewport anchoring when `loadOlder()` prepends turns,
/// and follows new streaming output only when pinned to the bottom.
struct ScrollToBottom<Content: View>: View {
  @ObservedObject var workspace: Workspace
  @ViewBuilder var content: () -> Content
  @State private var following = true
  @State private var visibleFrames = [String: TranscriptTurnBounds]()

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(spacing: 0) {
          content()
          Color.clear.frame(height: 1).id("bottom")
        }
        .onPreferenceChange(VisibleTurnFramesKey.self) { visibleFrames = $0 }
        .onGeometryChange(for: TranscriptPosition?.self) { geometry in
          geometry.bounds(of: .scrollView).map {
            TranscriptPosition(height: geometry.size.height, viewport: $0)
          }
        } action: { current in
          guard let current else { return }
          let turnIDs = workspace.timelines.map(\.turn.id)
          let visibleTurnID = TranscriptAnchorStore.topmostVisibleTurnID(
            frames: visibleFrames.mapValues { ($0.minY, $0.maxY) },
            orderedTurnIDs: turnIDs)
          let directive = workspace.readingAnchors.geometryChanged(
            session: workspace.selected,
            metrics: current.metrics,
            visibleTurnID: visibleTurnID,
            loadedTurnIDs: turnIDs)
          apply(directive, proxy: proxy)
        }
      }
      .onChange(of: workspace.timelines.first?.turn.id) { old, new in
        let directive = workspace.readingAnchors.timelinesChanged(
          session: workspace.selected,
          oldFirstTurnID: old,
          newFirstTurnID: new,
          loadedTurnIDs: workspace.timelines.map(\.turn.id))
        apply(directive, proxy: proxy)
        openReport(proxy)
      }
      .onChange(of: workspace.selected, initial: true) { old, new in
        visibleFrames = [:]
        if let old, old != new, workspace.active.contains(old) {
          workspace.readingAnchors.leftUnfinished(old)
        }
        let directive = workspace.readingAnchors.selectSession(
          from: old, to: new, loadedTurnIDs: workspace.timelines.map(\.turn.id))
        apply(directive, proxy: proxy)
        openReport(proxy)
      }
      .onChange(of: workspace.selected.map { workspace.active.contains($0) } ?? false) { _, sending in
        if sending { jumpToLatest(proxy) }
      }
      .onChange(of: workspace.revealedTurn, initial: true) { _, turn in
        if let turn { aim(at: turn, proxy) }
      }
      .onChange(of: workspace.revealedSection) { _, section in
        guard let section, let session = workspace.selected else { return }
        // Off the live end first, or new output would pull the page back down.
        let directive = workspace.readingAnchors.reveal(
          session: session, turnID: section.turn, loadedTurnIDs: workspace.timelines.map(\.turn.id))
        apply(directive, proxy: proxy)
        for delay in [0.0, 0.15] {
          DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard workspace.selected == session else { return }
            withAnimation(.snappy(duration: 0.25)) {
              proxy.scrollTo(AnswerText.headingID(section.turn, section.heading), anchor: .top)
            }
          }
        }
        workspace.revealedSection = nil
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

  private func aim(at turn: String, _ proxy: ScrollViewProxy) {
    guard let session = workspace.selected else { return }
    // Rows above are measured lazily, so aim a second time once they are laid out.
    for delay in [0.0, 0.15] {
      DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
        guard workspace.selected == session else { return }
        let directive = workspace.readingAnchors.reveal(
          session: session, turnID: turn, loadedTurnIDs: workspace.timelines.map(\.turn.id))
        apply(directive, proxy: proxy)
      }
    }
  }

  /// A finished report is read from its beginning, unlike a chat, which continues at its end.
  private func openReport(_ proxy: ScrollViewProxy) {
    guard let session = workspace.selected, let last = workspace.timelines.last?.turn,
      workspace.readingAnchors.firstOpening(session), workspace.revealedTurn == nil,
      last.status == "completed", workspace.item?.kind == .research
    else { return }
    aim(at: last.id, proxy)
  }

  private func apply(_ directive: TranscriptScrollDirective, proxy: ScrollViewProxy) {
    let nextFollowing = workspace.readingAnchors.isFollowing(workspace.selected)
    if nextFollowing != following { following = nextFollowing }
    switch directive {
    case .none:
      break
    case .scrollToBottom:
      proxy.scrollTo("bottom", anchor: .bottom)
    case .scrollToTurn(let id, let anchorTop):
      proxy.scrollTo(id, anchor: anchorTop ? .top : .bottom)
    }
  }

  private func jumpToLatest(_ proxy: ScrollViewProxy) {
    let directive = workspace.readingAnchors.jumpToLatest(session: workspace.selected)
    apply(directive, proxy: proxy)
  }
}
