import SwiftUI

extension EchoLayout {
  /// Where the disc and the ring sit as they trade places: 0 is the mark at rest, the disc on the left in front; 1 is
  /// the two swapped; in between, each moves along the line between their places. A spring's overshoot past either
  /// end carries on along the same line, so its bounce shows.
  ///
  /// - Parameter swap: How far the two have traded places.
  /// - Returns: The disc's centre and the ring's.
  static func centres(swap: Double) -> (front: CGPoint, behind: CGPoint) {
    let travel = (behind.x - front.x) * swap
    return (CGPoint(x: front.x + travel, y: front.y), CGPoint(x: behind.x - travel, y: behind.y))
  }
}
