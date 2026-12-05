import SwiftUI

/// The measures of a window with a sidebar and a card, as AppKit draws a unified toolbar's on macOS 26: where the
/// window buttons stand in the title band, and the card's inset and corner.
public enum WindowChrome {
  /// From the window's leading edge to the window buttons, measured.
  static let lightsInset: CGFloat = 19
  /// The three window buttons, 14 across and 9 apart, measured.
  static let lightsWidth: CGFloat = 60
  /// The title band a unified toolbar makes, measured; the window buttons and toolbar items are centred in it.
  public static let titleBand: CGFloat = 52
  /// The title bar of a window with no toolbar, as Setup's, measured.
  static let plainTitleBar: CGFloat = 32
  /// The line the window buttons, the sidebar toggle, the header's words and its controls all sit on.
  static let centreLine = titleBand / 2
  /// The card's inset from the window's trailing and bottom edges, and the sidebar's from its top.
  static let cardInset = Spacing.s
  /// The window's own corner on macOS 26, measured.
  static let windowRadius: CGFloat = 16
  /// The card's corner: the window's less the card's inset, so the two curves run side by side.
  static let cardRadius = windowRadius - cardInset
}
