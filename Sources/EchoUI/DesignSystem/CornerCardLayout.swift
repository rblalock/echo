import SwiftUI

/// The corner card's sizes: the card in the picture's corner while files go, and in the main window's while Echo
/// updates.
public enum CornerCardLayout {
  /// The most it spreads, past which its words wrap.
  public static let width: CGFloat = 300
  /// Its symbol's square.
  static let symbol: CGFloat = 20
  /// Its words' inset from its edge: less on the trailing side, where the close button's own circle gives room.
  static let padding = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 8)
  /// Its distance from the bottom and trailing edges of what it stands on.
  public static let inset = Spacing.m
  /// The lines its main line wraps to before it is cut short, where a presenter doesn't let it run on.
  public static let lines = 2
}
