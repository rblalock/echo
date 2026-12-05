import SwiftUI

/// Echo's mark while connecting, with three rings leaving it in turn, each widening as it fades, for as long as it
/// shows. With Reduce Motion on there are no rings and the mark holds still, dimmed.
struct EchoRings: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var start = Date.now

  var body: some View {
    ZStack {
      if !reduceMotion {
        TimelineView(.animation) { context in
          ZStack {
            ForEach(0..<MainLayout.ringCount, id: \.self) { ring in
              pulse(Self.phase(ring, at: context.date.timeIntervalSince(start)))
            }
          }
        }
      }
      EchoMark(active: false)
        .foregroundStyle(Color.accentColor)
        .opacity(reduceMotion ? Motion.breatheStill : 1)
        .frame(width: MainLayout.ringMark, height: MainLayout.ringMark)
    }
    .frame(width: MainLayout.rings, height: MainLayout.rings)
    .accessibilityHidden(true)
  }

  private func pulse(_ phase: Double?) -> some View {
    Circle()
      .stroke(Color.accentColor, lineWidth: MainLayout.ringWidth)
      .scaleEffect(Self.scale(phase))
      .opacity(Self.opacity(phase))
  }

  // How far a ring is through its pulse, eased, or nil before it first starts.
  private static func phase(_ ring: Int, at elapsed: TimeInterval) -> Double? {
    let since = elapsed - Motion.ringStagger * Double(ring)
    guard since >= 0 else { return nil }
    let through = since.truncatingRemainder(dividingBy: Motion.ringPulse) / Motion.ringPulse
    return Motion.ringCurve.value(at: through)
  }

  private static func scale(_ phase: Double?) -> Double {
    guard let phase else { return MainLayout.ringFrom }
    return MainLayout.ringFrom + (MainLayout.ringTo - MainLayout.ringFrom) * phase
  }

  private static func opacity(_ phase: Double?) -> Double {
    guard let phase else { return 0 }
    return MainLayout.ringOpacity * (1 - phase)
  }
}

#if DEBUG
  #Preview("Pulsing") {
    EchoRings()
      .padding(Spacing.xxxl)
      .background(Palette.card)
  }

  #Preview("Pulsing, dark") {
    EchoRings()
      .padding(Spacing.xxxl)
      .background(Palette.card)
      .preferredColorScheme(.dark)
  }
#endif
