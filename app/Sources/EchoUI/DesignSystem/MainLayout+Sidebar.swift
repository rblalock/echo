import SwiftUI

extension MainLayout {
  /// The window's width from which the sidebar stands beside the card, left only under 688: the card keeps 456 beside
  /// it at 700, room for its header's controls.
  public static let wholeSidebar = Threshold(risesAt: 700, room: fitRoom)

  /// The room the sidebar takes at the window's leading edge: its width, or none while hidden. Its content keeps its
  /// width as it hides, so its rows are cut off by its edge rather than laid out again.
  ///
  /// - Parameter mode: How the sidebar stands.
  /// - Returns: The room.
  static func sidebarRoom(_ mode: SidebarMode) -> CGFloat {
    mode == .hidden ? .zero : sidebarWidth
  }

  /// The card's inset from the sidebar, which already keeps them apart, or from the window's edge while it is hidden.
  ///
  /// - Parameter mode: How the sidebar stands.
  /// - Returns: The card's leading inset.
  static func cardLeading(_ mode: SidebarMode) -> CGFloat {
    mode == .hidden ? WindowChrome.cardInset : .zero
  }

  /// Where the window buttons end, from the window's top-leading corner: their trailing edge, and their middle. The
  /// window measures its own, as their place differs between macOS versions; this, macOS 26's, stands in until it has.
  public static let windowButtons = CGPoint(
    x: WindowChrome.lightsInset + WindowChrome.lightsWidth,
    y: WindowChrome.centreLine
  )

  /// Where the sidebar toggle stands in the window: a gap after the window buttons and level with them, in a window and
  /// in full screen alike, where the buttons come with the title bar. It never moves as the sidebar hides or shows.
  ///
  /// - Parameter buttons: Where the window buttons end (``windowButtons``).
  /// - Returns: The toggle's top-leading corner.
  static func toggleOrigin(buttons: CGPoint) -> CGPoint {
    CGPoint(x: buttons.x + lightsGap, y: buttons.y - toggleSide / 2)
  }

  /// The header's inset before its words: its own beside the sidebar; with the sidebar hidden, enough to clear the
  /// window buttons and the toggle.
  ///
  /// - Parameters:
  ///   - mode: How the sidebar stands.
  ///   - buttons: Where the window buttons end.
  ///   - stageTakesScreen: Whether the stage takes the screen, when the header starts at the window's edge rather
  ///     than the card's.
  /// - Returns: The header's leading inset.
  static func headerLeading(mode: SidebarMode, buttons: CGPoint, stageTakesScreen: Bool) -> CGFloat {
    guard mode == .hidden else { return headerInset }
    let start = stageTakesScreen ? .zero : WindowChrome.cardInset
    return toggleOrigin(buttons: buttons).x + toggleSide + toggleClearance - start
  }
}
