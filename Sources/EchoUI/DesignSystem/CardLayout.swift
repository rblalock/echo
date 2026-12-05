import SwiftUI

/// The windows of the glass cards: the menu bar panel, the banner, the prompt, the guide and the guard note.
public enum CardLayout {
  /// Room around a card inside its window. A card's glass draws a soft shadow past its edge, which a window of the
  /// card's own size cut off square at its corners; in 24 pt it fades out (macOS 27).
  public static let room: CGFloat = 24
}
