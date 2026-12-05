import CoreGraphics
import EchoUI

/// The main window's full screen, kept in this one place, with the rules for going into it and out of it: where the
/// window is, whether it is on its way and how far out, the frame and screen it comes back to, the size macOS proposes
/// for it, and the title bar's measures there. Each step answers the picture's room to tell the other Mac ahead, if
/// any.
struct FullScreenState: Equatable {
  /// Whether the window is in full screen, or on its way there.
  private(set) var isFullScreen = false
  /// The window on its way into full screen or out of it, from macOS's will to its did.
  private(set) var change: ScreenChange?
  /// The window's frame before full screen, which macOS gives back as it leaves.
  private(set) var frameBeforeFullScreen: CGRect?
  /// The visible frame of the window's screen before full screen, where it goes back to: in full screen the screen's
  /// visible frame leaves out the menu bar and the Dock that come back.
  private(set) var visibleBeforeFullScreen: CGRect?
  /// The height a title bar that stays in full screen covers, as when the menu bar is set never to hide; 0 for one
  /// that only comes with the menu bar, and outside full screen.
  private(set) var band: CGFloat = .zero
  /// The title bar's height in full screen, as macOS lays it out, which the sidebar over the picture keeps clear of.
  private(set) var barHeight = WindowChrome.titleBand
  /// The number of the screen the window was on before full screen.
  private(set) var screenBeforeFullScreen: UInt32?
  // The content's size as the window sets off out of full screen, and where it goes, which the window's chrome grows
  // in between (``chromeShare(window:)``).
  private var exitFrom: CGSize?
  private var exitTo: CGSize?
  // The last band a title bar that stays covered, for the size told ahead the next time one stays.
  private var stayingBand: CGFloat = .zero
  // The room the picture goes to in full screen, told from the size macOS proposes, which is exact where the screen's
  // frame isn't, as for a tile. It may come just after the window sets off or just before; a proposal that differs
  // from the one told is told again.
  private var proposedSize: CGSize?
  private var told: CGSize?

  /// Whether the window has landed, in full screen or out of it.
  var hasLanded: Bool {
    change == nil
  }

  /// The window sets off into full screen.
  ///
  /// - Parameters:
  ///   - frame: The window's frame as it sets off, or where it was going if it was moving.
  ///   - visible: The visible frame of its screen.
  ///   - screen: Its screen's number.
  ///   - barStays: Whether the title bar will stay in full screen, as the options macOS proposed say.
  /// - Returns: The picture's room in full screen, to tell ahead, if macOS has proposed the size already.
  mutating func enter(from frame: CGRect, within visible: CGRect?, screen: UInt32?, barStays: Bool) -> CGSize? {
    change = .entering
    isFullScreen = true
    frameBeforeFullScreen = frame
    visibleBeforeFullScreen = visible
    screenBeforeFullScreen = screen
    told = nil
    return proposedSize.flatMap { tell($0, barStays: barStays) }
  }

  /// The window sets off out of full screen, its content going from one size to another in one motion.
  ///
  /// - Parameters:
  ///   - content: The content's size as it sets off.
  ///   - target: The content's size in the frame it goes to.
  /// - Returns: The picture's room there, to tell ahead.
  mutating func leave(from content: CGSize, to target: CGSize) -> CGSize {
    change = .leaving
    isFullScreen = false
    exitFrom = content
    exitTo = target
    return MainLayout.pictureRoom(window: target, isFullScreen: false, band: .zero, chromeShare: 1)
  }

  /// How much of the window's chrome, the card's inset and edge, the header and the stage's inset, shows at `window`:
  /// all of it, but on the way out of full screen as much as the window has come of its way, from none at the screen's
  /// size to all at the frame it goes to, so the picture and the chrome round it change in one motion. The way is read
  /// on the side that changes more, as a window may leave as wide as the screen; with neither changing, all shows.
  ///
  /// - Parameter window: The content's size now.
  /// - Returns: The share, from 0 to 1.
  func chromeShare(window: CGSize) -> CGFloat {
    guard change == .leaving, let exitFrom, let exitTo else {
      return 1
    }
    let across = exitFrom.width - exitTo.width
    let down = exitFrom.height - exitTo.height
    let share =
      if abs(across) >= abs(down) {
        across == .zero ? 1 : (exitFrom.width - window.width) / across
      } else {
        (exitFrom.height - window.height) / down
      }
    return min(max(share, .zero), 1)
  }

  /// macOS proposes the window's size in full screen. Ahead of the window setting off it is kept; on the way in it is
  /// the picture's room, told once unless it changes; after landing and as the window leaves it is not where it goes.
  ///
  /// - Parameters:
  ///   - size: The size proposed.
  ///   - barStays: Whether the title bar will stay in full screen.
  /// - Returns: The picture's room, to tell ahead, if it is to be told.
  mutating func propose(_ size: CGSize, barStays: Bool) -> CGSize? {
    switch change {
    case nil where !isFullScreen:
      proposedSize = size
      return nil
    case .entering:
      return tell(size, barStays: barStays)
    default:
      return nil
    }
  }

  /// The window has landed, whichever way it set off, or whether macOS refused. A second landing for the same change,
  /// as a refused exit followed by the real one, changes nothing.
  ///
  /// - Parameters:
  ///   - isFullScreen: Whether the window is in full screen now.
  ///   - band: The height a title bar that stays covers in full screen, else 0.
  mutating func land(isFullScreen: Bool, band: CGFloat) {
    change = nil
    self.isFullScreen = isFullScreen
    exitFrom = nil
    exitTo = nil
    proposedSize = nil
    told = nil
    measure(band: band)
  }

  /// The band a title bar that stays covers, measured again as the window's layout rect changes.
  ///
  /// - Parameter band: Its height, or 0.
  mutating func measure(band: CGFloat) {
    self.band = isFullScreen && hasLanded ? band : .zero
    if self.band > .zero {
      stayingBand = self.band
    }
  }

  /// The title bar in full screen took its height.
  ///
  /// - Parameter height: Its height.
  mutating func measure(barHeight height: CGFloat) {
    barHeight = height
  }

  private mutating func tell(_ size: CGSize, barStays: Bool) -> CGSize? {
    guard size != told else {
      return nil
    }
    told = size
    let band = barStays ? stayingBand : .zero
    return MainLayout.pictureRoom(window: size, isFullScreen: true, band: band, chromeShare: 1)
  }
}
