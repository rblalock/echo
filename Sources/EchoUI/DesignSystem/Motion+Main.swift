import SwiftUI

extension Motion {
  /// The standard ease, gentle at both ends and quicker to start, which the window's fades use.
  static let ease = (0.25, 0.1, 0.25, 1.0)
  /// The curve a page or the header's controls come in on, landing gently.
  static let arrive = (0.22, 0.9, 0.3, 1.0)
  /// The sidebar hiding or showing, the card's edge and the header's inset with it, and the sidebar sliding over the
  /// card: no bounce, and pressed again mid-way it turns back from where it is.
  static let slide = Animation.spring(duration: slideDuration, bounce: 0)
  /// How long the sidebar slides, which the window growing to a picture's shape takes too, so the two read as one.
  public static let slideDuration = 0.35
  /// What every change takes under Reduce Motion: a fade, never a slide or a rise.
  static let reduced = Animation.easeOut(duration: 0.2)
  /// The picture fading in as it first arrives, starting with the slide: opacity only, never a zoom.
  static let pictureIn = eased(0.45)
  /// The card's ground darkening as the picture arrives, and lightening as the visit ends.
  static let cardGround = eased(0.4)
  /// The header's words and the toggle's ink turning with the card's ground.
  static let headerInk = eased(0.35)
  /// A page, the header's controls or the prompt's card coming in, with a small rise.
  static let stageIn = Animation.timingCurve(arrive.0, arrive.1, arrive.2, arrive.3, duration: 0.35)
  /// A pressed fill easing back once it is let go; it lands at once as it is pressed.
  static let pressRelease = Animation.easeOut(duration: 0.12)
  /// One ring of the connecting mark, from small and faint to wide and gone.
  static let ringPulse = 1.6
  /// How far apart the three rings start.
  static let ringStagger = 0.53
  /// The rings' curve: quick to leave the mark, slow to fade.
  static let ringCurve = UnitCurve.bezier(
    startControlPoint: UnitPoint(x: 0.2, y: 0.7),
    endControlPoint: UnitPoint(x: 0.3, y: 1)
  )
  /// The control hint: in with a rise, held, then out; 4.2 s in all.
  static let hintIn = 0.5
  static let hintHold = 2.86
  static let hintOut = 0.84

  /// A row or a round button lighting under the pointer: quickly as it arrives, a little slower as it leaves.
  ///
  /// - Parameter isHovered: Whether the pointer is over it now.
  /// - Returns: The animation for that change.
  static func hover(_ isHovered: Bool) -> Animation {
    .easeOut(duration: isHovered ? 0.12 : 0.2)
  }

  /// The standard ease (``ease``) over `duration` seconds.
  ///
  /// - Parameter duration: The duration in seconds.
  /// - Returns: The animation.
  static func eased(_ duration: Double) -> Animation {
    .timingCurve(ease.0, ease.1, ease.2, ease.3, duration: duration)
  }
}
