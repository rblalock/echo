import SwiftUI

extension Motion {
  /// The ghost appearing on the card's icon, in seconds into its loop.
  static let ghostAppear: TimeInterval = 0.3
  /// The ghost having travelled into System Settings' list.
  static let ghostTravel: TimeInterval = 1.6
  /// The ghost having landed, smaller, and faded.
  public static let ghostLand: TimeInterval = 2.0
  /// The ghost's whole loop; past its landing it rests unseen.
  public static let ghostCycle: TimeInterval = 3.0
  /// The loops the ghost shows for one step before it rests: enough to show the way, not so many that it nags.
  public static let ghostLoops = 3
  /// How much smaller the ghost ends as it lands, as if dropped into the list.
  static let ghostShrink = 0.15
  /// How often the ghost is drawn while it moves: smooth enough for a demonstration, and light.
  static let ghostFrame: TimeInterval = 1.0 / 30
}
