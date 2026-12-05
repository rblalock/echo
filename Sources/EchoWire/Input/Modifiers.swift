/// The modifier keys held with a key, exactly as they were on the viewer.
public struct Modifiers: OptionSet, Sendable, Hashable {
  /// Shift.
  public static let shift = Modifiers(rawValue: 1)
  /// Control.
  public static let control = Modifiers(rawValue: 2)
  /// Option.
  public static let option = Modifiers(rawValue: 4)
  /// Command.
  public static let command = Modifiers(rawValue: 8)
  /// Caps Lock, when on.
  public static let capsLock = Modifiers(rawValue: 16)
  /// The Fn key.
  public static let function = Modifiers(rawValue: 32)

  static let known: Modifiers = [.shift, .control, .option, .command, .capsLock, .function]

  /// The bits.
  public let rawValue: UInt8

  /// Creates a set from its bits.
  ///
  /// - Parameter rawValue: The bits.
  public init(rawValue: UInt8) {
    self.rawValue = rawValue
  }
}
