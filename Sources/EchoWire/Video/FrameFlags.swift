/// What kind of frame a ``Frame`` is.
public struct FrameFlags: OptionSet, Sendable {
  /// A key frame: it decodes on its own and carries the parameter sets.
  public static let keyFrame = FrameFlags(rawValue: 1)
  /// The same picture as the frame before, sent again finer because the screen is still.
  public static let sharpening = FrameFlags(rawValue: 2)

  static let known: FrameFlags = [.keyFrame, .sharpening]

  /// The flags as one byte.
  public let rawValue: UInt8

  /// Creates flags from their byte.
  ///
  /// - Parameter rawValue: The byte.
  public init(rawValue: UInt8) {
    self.rawValue = rawValue
  }
}
