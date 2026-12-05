import SwiftUI

/// The permission guide's sizes: the card beside System Settings, its icon to drag, its steps and the ghost that shows
/// the way.
public enum GuideLayout {
  /// The card's width: room for a step's line beside its mark, narrow enough to sit beside System Settings.
  public static let width: CGFloat = 300
  /// The well the icon sits in: the icon and its margin.
  static let well: CGFloat = 96
  /// Echo's icon to drag, and the ghost's, the size Finder shows an app at.
  public static let icon: CGFloat = 64
  /// A step's number, tick or dot.
  static let stepMark: CGFloat = 20
  /// How far a step's mark sits with its middle above the line's baseline: half the body's cap height, so the mark
  /// centres on the step's first line.
  static let stepMarkLift: CGFloat = 4.5
  /// How much of the ghost shows at most, so it reads as a demonstration and never as a second icon.
  static let ghostOpacity = 0.7
  /// How far the ghost's overlay reaches past System Settings and the card, so the ghost is never cut at their edges.
  public static let ghostMargin: CGFloat = 80
  /// The hand carrying the ghost.
  static let ghostHand: CGFloat = 22
  /// How far the hand sits past the icon's corner.
  static let ghostHandOffset: CGFloat = 8
}
