import SwiftUI

/// A measure the layout gives way at, with room past it, so a window held near it never flickers between two layouts:
/// rising, the layout above is taken only at ``high``; falling, it is left only under ``low``.
public struct Threshold: Equatable, Sendable {
  /// What a measure falls under to leave the layout above.
  public let low: CGFloat
  /// What a measure rises to to take the layout above.
  public let high: CGFloat

  /// A threshold whose layout above is taken at `value` and left only `room` under it.
  public init(risesAt value: CGFloat, room: CGFloat) {
    low = value - room
    high = value
  }

  /// Whether `value` stands in the layout above: at ``high`` or past it, or past ``low`` while it stood there already.
  ///
  /// - Parameters:
  ///   - value: The measure now.
  ///   - wasAbove: Whether the layout above stood until now.
  /// - Returns: Whether it stands now.
  public func isAbove(_ value: CGFloat, wasAbove: Bool) -> Bool {
    value >= (wasAbove ? low : high)
  }
}
