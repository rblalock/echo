import SwiftUI

/// A page, the header's controls or the switch prompt's card coming in: it fades in from a little below on
/// ``Motion/stageIn``, and goes with a fade. With Reduce Motion it only fades.
struct PageEntrance: Transition {
  /// How far below its place it starts.
  let rise: CGFloat

  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .offset(y: phase == .willAppear ? rise : 0)
  }

  /// The entrance with its own timing, whatever the change around it animates with.
  ///
  /// - Parameters:
  ///   - reduceMotion: Whether Reduce Motion is on.
  ///   - leaving: How it fades as it goes: a quick cross-fade by default.
  /// - Returns: The transition.
  static func arriving(
    reduceMotion: Bool,
    leaving: Animation = Motion.strong(Motion.crossFade)
  ) -> some Transition {
    AsymmetricTransition(
      insertion: PageEntrance(rise: reduceMotion ? 0 : MainLayout.stageRise)
        .animation(reduceMotion ? Motion.reduced : Motion.stageIn),
      removal: OpacityTransition()
        .animation(leaving)
    )
  }
}
