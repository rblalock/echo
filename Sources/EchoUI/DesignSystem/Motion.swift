import SwiftUI

/// Motion: at once, or a short fade on one strong ease-out curve. No zoom, bounce or slide on the picture. Keyboard
/// toggles answer at once; a segmented choice's highlight glides on a spring to show where the choice went.
public enum Motion {
  /// The strong ease-out every fade uses: fast to start, gentle to land.
  public static let curve = (0.23, 1.0, 0.32, 1.0)
  /// The panel's fade as it closes.
  public static let panelClose = 0.1
  /// The panel's rows coming, going and changing, and the panel's height following them.
  public static let panelChange = 0.2
  /// The corner card coming, going, or changing shape around its next message as its words cross-fade, in one
  /// animation: as long as a window easing to its new frame, long enough to follow, short enough that its words never
  /// wait.
  public static let cardReshape = windowFit
  /// A row lighting under the pointer, and letting go.
  static let lightIn = 0.06
  static let lightOut = 0.15
  /// A card (the prompt, the banner) coming in.
  public static let cardIn = 0.15
  /// A card going out, a little faster.
  public static let cardOut = 0.1
  /// A window easing to a new frame, as the permission guide's dock does.
  public static let windowFit = 0.25
  /// The glyph settling to full after breathing.
  public static let glyphSettle = 0.2
  /// A change of state on the card: a message giving way to the picture.
  public static let crossFade = 0.15
  /// One breath of the glyph while connecting, in seconds.
  public static let breath = 1.2
  /// The glyph's dimmest while breathing.
  public static let breatheLow = 0.35
  /// The glyph and the viewer's connecting mark, held still with Reduce Motion on.
  public static let breatheStill = 0.6
  /// A segmented choice's highlight gliding to the chosen segment, as Watch to Control or Fit to 100%: a spring with a
  /// touch of give, long enough to see it travel. The input itself changes at once, only the highlight moves.
  static let segmentSlide = Animation.spring(duration: 0.35, bounce: 0.12)
  /// The control ring going out; it comes in at once, with the control it shows.
  static let ringOut = strong(0.12)
  /// The control note coming in.
  static let noteIn = strong(0.15)
  /// How long a passing note in the viewer holds, such as that the Mac's clipboard can't be read.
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
  /// How long files coming from the other Mac go before their card shows, so a small copy never flashes a ring.
  public static let fetchDelay = Duration.milliseconds(500)
  /// How long connecting goes on before the viewer says it is still connecting and what to check.
  public static let stillConnecting = Duration.seconds(10)
  /// How long a picture stays paused, dimmed with Reconnecting in the header, before the chip says so over it too:
  /// the picture pauses after a second of silence, so the chip comes three seconds into a stall, which a standby
  /// link taking over usually beats.
  public static let reconnectingChip = Duration.seconds(2)
  /// How long a reconnect goes on before the viewer says what to check and how long it keeps trying.
  public static let stillReconnecting = Duration.seconds(15)
  /// How long the prompt holds after its request ran out, saying so, before it fades.
  public static let promptRanOut = Duration.seconds(2)
  /// One crossing of Echo's mark while connecting, in seconds: the disc and the ring trading places.
  static let markSwap = 0.9
  /// The touch of give as the mark's parts land in their new places.
  static let markSwapBounce = 0.12
  /// How long the mark rests at each end before crossing back, in seconds.
  static let markHold = 0.5
  /// How small a tick starts as it comes in: from a little under its size, never from nothing.
  static let markFrom = 0.8
  /// A tick landing once a permission is on: a spring with a little give, the one mark that overshoots, as it answers
  /// something the person did.
  static let tickIn = Animation.spring(duration: 0.3, bounce: 0.2)
  /// A number changing in place, as the prompt's countdown: its digits roll to the new one.
  static let numberChange = strong(0.25)

  /// The strong curve over `duration` seconds, for SwiftUI.
  ///
  /// - Parameter duration: The duration in seconds.
  /// - Returns: The animation.
  public static func strong(_ duration: Double) -> Animation {
    .timingCurve(curve.0, curve.1, curve.2, curve.3, duration: duration)
  }
}
