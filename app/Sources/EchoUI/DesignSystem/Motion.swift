import SwiftUI

/// Motion: at once, or a short fade on one strong ease-out curve. No zoom, bounce or slide on the picture. Keyboard
/// toggles answer at once; a segmented choice's highlight glides on a spring to show where the choice went.
public enum Motion {
  /// The strong ease-out every fade uses: fast to start, gentle to land.
  public static let curve = (0.23, 1.0, 0.32, 1.0)
  /// The panel's fade as it closes.
  public static let panelClose = 0.1
  /// The panel growing and fading in as it opens.
  static let panelOpen = 0.18
  /// The panel's rows coming, going and changing, and the panel's height following them.
  public static let panelChange = 0.2
  /// A row lighting under the pointer, and letting go.
  static let lightIn = 0.06
  static let lightOut = 0.15
  /// A card (the prompt, the banner) coming in.
  public static let cardIn = 0.15
  /// A card going out, a little faster.
  public static let cardOut = 0.1
  /// The viewer window taking the other display's shape.
  public static let windowFit = 0.25
  /// The glyph settling to full after breathing.
  public static let glyphSettle = 0.2
  /// A change of state in a window: a message giving way to the picture.
  public static let crossFade = 0.15
  /// One breath of the glyph and the connecting mark, in seconds.
  public static let breath = 1.2
  /// The glyph's dimmest while breathing.
  public static let breatheLow = 0.35
  /// The glyph held still with Reduce Motion on.
  public static let breatheStill = 0.6
  /// A segmented choice's highlight gliding to the chosen segment, as Watch to Control or Fit to 100%: a spring with a
  /// touch of give, long enough to see it travel. The input itself changes at once, only the highlight moves.
  static let segmentSlide = Animation.spring(duration: 0.35, bounce: 0.12)
  /// The control ring going out; it comes in at once, with the control it shows.
  static let ringOut = strong(0.12)
  /// The control note coming in.
  static let noteIn = strong(0.15)
  /// How long a passing note in the viewer holds, such as one Mac at a time.
  public static let passingNote = Duration.seconds(6)
  /// How long the banner holds after a session starts or changes, before it fades: long enough to read and reach Stop;
  /// the glyph goes on showing the session, and the panel has Stop.
  public static let bannerHold = Duration.seconds(5)
  /// How long the control note holds.
  public static let noteHold = Duration.milliseconds(2400)
  /// The control note going out.
  static let noteOut = strong(0.3)
  /// How long connecting waits before it shows, so a quick connect never flashes it.
  public static let connectingDelay = Duration.milliseconds(300)

  /// The strong curve over `duration` seconds, for SwiftUI.
  ///
  /// - Parameter duration: The duration in seconds.
  /// - Returns: The animation.
  public static func strong(_ duration: Double) -> Animation {
    .timingCurve(curve.0, curve.1, curve.2, curve.3, duration: duration)
  }
}
