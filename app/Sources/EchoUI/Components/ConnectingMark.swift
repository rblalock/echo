import SwiftUI

/// Echo's mark while connecting: the disc and the ring trade places and back on a gentle spring, resting at each end.
/// With Reduce Motion on, it holds still and dimmed. It runs only while it shows: leaving with its message ends it.
struct ConnectingMark: View {
  let side: CGFloat
  let moves: Bool?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the mark.
  ///
  /// - Parameters:
  ///   - side: The side of the square it is drawn in.
  ///   - moves: Whether it swaps; nil follows Reduce Motion.
  init(side: CGFloat, moves: Bool? = nil) {
    self.side = side
    self.moves = moves
  }

  private var moving: Bool {
    moves ?? !reduceMotion
  }

  var body: some View {
    Group {
      if moving {
        KeyframeAnimator(initialValue: Double.zero, repeating: true) { swap in
          EchoMark(active: false, swap: swap)
        } keyframes: { _ in
          KeyframeTrack {
            LinearKeyframe(0, duration: Motion.markHold)
            SpringKeyframe(1, duration: Motion.markSwap, spring: Self.crossing)
            LinearKeyframe(1, duration: Motion.markHold)
            SpringKeyframe(0, duration: Motion.markSwap, spring: Self.crossing)
          }
        }
      } else {
        EchoMark(active: false)
          .opacity(Motion.breatheStill)
      }
    }
    .foregroundStyle(.secondary)
    .frame(width: side, height: side)
    .accessibilityHidden(true)
  }

  private static let crossing = Spring(duration: Motion.markSwap, bounce: Motion.markSwapBounce)
}

#if DEBUG
  #Preview("Swapping") {
    ConnectingMark(side: ViewerLayout.connectingMark, moves: true)
      .padding()
  }

  #Preview("Held still") {
    ConnectingMark(side: ViewerLayout.connectingMark, moves: false)
      .padding()
  }
#endif
