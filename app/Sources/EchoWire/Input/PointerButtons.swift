/// The pointer buttons held.
public struct PointerButtons: OptionSet, Sendable, Hashable {
  /// The primary button.
  public static let left = PointerButtons(rawValue: 1)
  /// The secondary button.
  public static let right = PointerButtons(rawValue: 2)
  /// The middle button, or any other.
  public static let other = PointerButtons(rawValue: 4)

  static let known: PointerButtons = [.left, .right, .other]

  /// The bits.
  public let rawValue: UInt8

  /// Creates a set from its bits.
  ///
  /// - Parameter rawValue: The bits.
  public init(rawValue: UInt8) {
    self.rawValue = rawValue
  }
}
