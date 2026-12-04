import SwiftUI

/// A tick coming in, as a permission turning on: it grows from a little under its size as it fades in. With Reduce
/// Motion it only fades.
struct MarkEntrance: Transition {
  /// How small it starts; one with Reduce Motion.
  let from: Double

  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .scaleEffect(phase.isIdentity ? 1 : from)
  }

  /// The tick's entrance, with its own timing, whatever the change around it animates with; it goes with a plain fade
  /// on the change's timing, as nothing that leaves bounces.
  ///
  /// - Parameter still: Whether Reduce Motion is on.
  /// - Returns: The transition.
  static func landing(still: Bool) -> some Transition {
    AsymmetricTransition(
      insertion: MarkEntrance(from: still ? 1 : Motion.markFrom)
        .animation(still ? Motion.strong(Motion.crossFade) : Motion.tickIn),
      removal: OpacityTransition()
    )
  }
}
