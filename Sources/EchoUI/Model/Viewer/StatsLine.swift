/// One line of the stats overlay: what is measured, and its value.
public struct StatsLine: Equatable, Sendable, Identifiable {
  /// What is measured; also tells the line apart.
  public var label: String
  /// The value, ready to read.
  public var value: String

  /// The line's identity: its label.
  public var id: String {
    label
  }

  /// Creates a line.
  ///
  /// - Parameters:
  ///   - label: What is measured.
  ///   - value: The value.
  public init(label: String, value: String) {
    self.label = label
    self.value = value
  }
}
