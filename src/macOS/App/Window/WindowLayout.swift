import AppKit
import SwiftUI

/// Window proportions. A new window is a golden rectangle sized to its screen, and side panels
/// start at the golden split. Whatever size the user chooses afterwards is kept.
enum WindowLayout {
  static let golden: CGFloat = 1.618
  /// The smallest window is golden too.
  static let minimum = CGSize(width: 900, height: 556)
  /// Used until the window knows its screen.
  static let fallback = CGSize(width: 1294, height: 800)
  static let sidebar: ClosedRange<CGFloat> = 220...380
  static let defaultSidebar: CGFloat = 260
  static let sidebarKey = "sidebarWidth"
  /// Bumped when the default size changes, so windows saved with an older default get the new one once.
  private static let revision = 1
  private static let revisionKey = "windowLayoutRevision"

  /// The largest comfortable golden rectangle: room around it, never over 960 points tall.
  static func size(in visible: CGSize) -> CGSize {
    var height = min(visible.height * 0.86, 960)
    var width = height * golden
    if width > visible.width * 0.9 {
      width = visible.width * 0.9
      height = width / golden
    }
    return CGSize(
      width: max(minimum.width, width.rounded()), height: max(minimum.height, height.rounded()))
  }

  @MainActor static func restoreDefault(_ window: NSWindow?, animate: Bool = true) {
    guard let window, let visible = (window.screen ?? .main)?.visibleFrame else { return }
    if window.styleMask.contains(.fullScreen) { return }
    let size = size(in: visible.size)
    let frame = NSRect(
      x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
      width: size.width, height: size.height)
    window.setFrame(frame.integral, display: true, animate: animate)
  }

  /// Once per default size, when the window first appears.
  @MainActor static func applyOnce(_ window: NSWindow) {
    let defaults = UserDefaults.standard
    guard defaults.integer(forKey: revisionKey) < revision else { return }
    defaults.set(revision, forKey: revisionKey)
    restoreDefault(window, animate: false)
  }
}

/// Finds the window behind the root view to give it its first size.
struct WindowSizer: NSViewRepresentable {
  final class Probe: NSView {
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard let window else { return }
      // After SwiftUI restored its saved frame.
      DispatchQueue.main.async { WindowLayout.applyOnce(window) }
    }
  }
  func makeNSView(context: Context) -> Probe { Probe() }
  func updateNSView(_ view: Probe, context: Context) {}
}

/// Drags the sidebar's edge; a double click puts back the default width.
struct SidebarHandle: View {
  @Binding var width: Double
  @State private var start: Double?
  @State private var hovering = false
  var body: some View {
    Rectangle()
      .fill(hovering || start != nil ? Palette.accent.opacity(0.6) : Palette.line)
      .frame(width: 1)
      .overlay {
        Color.clear.frame(width: 9).contentShape(Rectangle())
          .onHover { inside in
            guard inside != hovering else { return }
            hovering = inside
            if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
          }
          .onDisappear { if hovering { NSCursor.pop() } }
          .onTapGesture(count: 2) { width = WindowLayout.defaultSidebar }
          .gesture(
            // The handle moves with the edge, so distances are measured in the window.
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
              .onChanged { value in
                let origin = start ?? width
                start = origin
                let range = WindowLayout.sidebar
                width = min(range.upperBound, max(range.lowerBound, origin + value.translation.width))
              }
              .onEnded { _ in start = nil })
      }
      .zIndex(1)
      .accessibilityElement()
      .accessibilityLabel("侧栏宽度")
      .accessibilityValue("\(Int(width))")
      .accessibilityAdjustableAction { direction in
        let step = direction == .increment ? 20.0 : -20.0
        let range = WindowLayout.sidebar
        width = min(range.upperBound, max(range.lowerBound, width + step))
      }
      .accessibilityIdentifier("sidebar-width")
  }
}
