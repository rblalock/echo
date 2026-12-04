/// The receiver's last message of a transfer that arrived whole: what became of it, and under what name.
public struct FileLanding: WireMessage {
  static let kind: UInt8 = 7

  /// What became of it.
  public let outcome: FileOutcome
  /// The first item's name as it was saved, which may differ from the one sent when that was taken.
  public let name: String

  /// Creates a landing.
  ///
  /// - Parameters:
  ///   - outcome: What became of it.
  ///   - name: The first item's name as saved.
  public init(outcome: FileOutcome, name: String) {
    self.outcome = outcome
    self.name = WireText.fitted(name)
  }

  init(from reader: inout ByteReader) throws(WireError) {
    guard let outcome = FileOutcome(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    self.outcome = outcome
    name = try reader.text()
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(outcome.rawValue)
    writer.text(name)
  }
}
