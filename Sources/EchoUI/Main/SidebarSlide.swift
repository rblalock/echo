import SwiftUI

/// How the sidebar stands as it moves, for the card beside it: the mode drawn now, which the card's edge and its
/// header's inset follow on the slide's spring; the mode it settles on; and the mode it last came to rest in. A line of
/// words lays out at the narrowest room any of them gives it, so its words are cut short once as the card narrows and
/// take more room only once the card has widened, never changing while the edge travels.
struct SidebarSlide: Equatable {
  /// The mode drawn now.
  var drawn: SidebarMode
  /// The mode the sidebar settles on.
  var settling: SidebarMode
  /// The mode it last came to rest in.
  var rested: SidebarMode

  /// The sidebar at rest in `mode`.
  init(_ mode: SidebarMode) {
    self.init(drawn: mode, settling: mode, rested: mode)
  }

  /// The sidebar as it moves.
  init(drawn: SidebarMode, settling: SidebarMode, rested: SidebarMode) {
    self.drawn = drawn
    self.settling = settling
    self.rested = rested
  }

  /// How much of the room the card gives it now a line of words holds back: as much as the card, less `leading`
  /// before the words, is wider in the mode drawn than in the narrowest of the three; none at rest.
  ///
  /// - Parameter leading: The inset before the line's words in a mode.
  /// - Returns: The room held back, at the line's trailing end.
  func wordsHold(leading: (SidebarMode) -> CGFloat) -> CGFloat {
    let most =
      [drawn, settling, rested]
      .map { Self.taken($0, leading: leading) }
      .max() ?? .zero
    return most - Self.taken(drawn, leading: leading)
  }

  // The window's width the sidebar, the card's leading inset and the line's own take in a mode; the rest is the same
  // in every mode.
  private static func taken(_ mode: SidebarMode, leading: (SidebarMode) -> CGFloat) -> CGFloat {
    MainLayout.sidebarRoom(mode) + MainLayout.cardLeading(mode) + leading(mode)
  }
}
