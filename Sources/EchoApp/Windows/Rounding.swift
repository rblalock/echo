import CoreGraphics

/// Sizes AppKit rounds: within half a point is its rounding, not a change, so a window isn't placed again for it.
enum Rounding {
  private static let tolerance: CGFloat = 0.5

  /// Whether two lengths differ by more than rounding.
  ///
  /// - Parameters:
  ///   - one: A length.
  ///   - other: Another.
  /// - Returns: Whether they really differ.
  static func differs(_ one: CGFloat, _ other: CGFloat) -> Bool {
    abs(one - other) > tolerance
  }
}
