import SwiftUI

/// Where the ghost travels: from the middle of the card's icon to where Echo lands in System Settings' list, in the
/// overlay's points from its top left, and when its loop began.
public struct DragGhostPath: Equatable, Sendable {
  /// The middle of the card's icon.
  public var from: CGPoint
  /// Where Echo lands in the list.
  public var to: CGPoint
  /// When its loop began, so each time it appears it starts on the icon.
  public var start: Date

  /// Creates the path.
  public init(from: CGPoint, to: CGPoint, start: Date) {
    self.from = from
    self.to = to
    self.start = start
  }

  /// The point `progress` of the way from the icon to the list.
  ///
  /// - Parameter progress: How far along, from 0 to 1.
  /// - Returns: The point.
  func point(at progress: Double) -> CGPoint {
    CGPoint(x: from.x + (to.x - from.x) * progress, y: from.y + (to.y - from.y) * progress)
  }
}
