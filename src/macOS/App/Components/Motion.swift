import SwiftUI

// MARK: - Running motion

/// Three dots that rise and brighten in turn: the app's "working" mark, used in
/// place of the system spinner. Reduced motion shows the dots still.
struct RunningDots: View {
  /// Nil takes the active agent's colour.
  var tint: Color? = nil
  var size: CGFloat = 5
  var spacing: CGFloat? = nil
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.agentSkin) private var skin

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
      let t = context.date.timeIntervalSinceReferenceDate
      HStack(spacing: spacing ?? size * 0.7) {
        ForEach(0..<3, id: \.self) { i in
          // A raised cosine pulse per dot, a third of a cycle apart.
          let phase = reduceMotion ? 0.5 : wave(t * 1.6 - Double(i) * 0.22)
          Circle()
            .fill(tint ?? skin.primary)
            .frame(width: size, height: size)
            .scaleEffect(0.7 + 0.3 * phase)
            .opacity(0.35 + 0.65 * phase)
            .offset(y: -size * 0.45 * phase)
        }
      }
      .frame(height: size * 1.6, alignment: .bottom)
    }
    .accessibilityHidden(true)
  }

  private func wave(_ x: Double) -> Double {
    let f = x - x.rounded(.down)
    return f < 0.5 ? (1 - cos(f * 4 * .pi)) / 2 : 0
  }
}

/// A status dot that breathes with a soft ring while something is live.
struct PulseDot: View {
  var tint: Color
  var size: CGFloat = 7
  var active = true
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: !active || reduceMotion)) { context in
      let f = active && !reduceMotion ? fraction(context.date.timeIntervalSinceReferenceDate) : 0
      ZStack {
        if active {
          Circle()
            .stroke(tint.opacity(0.55 * (1 - f)), lineWidth: 1.5)
            .frame(width: size, height: size)
            .scaleEffect(1 + 1.4 * f)
        }
        Circle().fill(tint).frame(width: size, height: size)
      }
      .frame(width: size * 2.6, height: size * 2.6)
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }

  private func fraction(_ t: Double) -> Double {
    let x = t / 1.4
    return x - x.rounded(.down)
  }
}

/// Text with a light band sweeping across it, for a live "thinking" label.
struct ShimmerText: View {
  let text: String
  var font: Font = Typo.ui
  var base: Color = Palette.text3
  var highlight: Color = Palette.text
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Text(text)
      .font(font)
      .foregroundStyle(base)
      .overlay {
        if !reduceMotion {
          TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let x = context.date.timeIntervalSinceReferenceDate / 1.8
            let f = x - x.rounded(.down)
            Text(text)
              .font(font)
              .foregroundStyle(highlight)
              .mask {
                GeometryReader { proxy in
                  let w = proxy.size.width
                  LinearGradient(
                    colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing
                  )
                  .frame(width: max(w * 0.45, 30))
                  .offset(x: -w * 0.45 + (w * 1.9) * f)
                }
              }
          }
        }
      }
  }
}
