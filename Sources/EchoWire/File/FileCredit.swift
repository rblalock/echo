/// More room for the sender, from the receiver: it has written this many more bytes of what it read, so as many more
/// may be on their way. The sender never has more than ``window`` of entries and data unread.
public struct FileCredit: WireMessage {
  static let kind: UInt8 = 10
  /// The bytes of entries and data, headers included, that may sit unread at once: a quarter of the least that stopped
  /// every lane when unread on a 2.4 GHz Wi-Fi (1 MiB from the viewer, 512 KiB from the shared Mac, macOS 26.2).
  public static let window = 256 * 1024

  /// How many more bytes may be sent.
  public let bytes: UInt32

  /// Creates a credit; nil for none, or for more than ``window``.
  ///
  /// - Parameter bytes: How many more bytes may be sent.
  public init?(bytes: Int) {
    guard Self.isAllowed(bytes) else {
      return nil
    }
    self.bytes = UInt32(bytes)
  }

  init(from reader: inout ByteReader) throws(WireError) {
    bytes = try reader.u32()
    guard Self.isAllowed(Int(bytes)) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(bytes)
  }

  private static func isAllowed(_ bytes: Int) -> Bool {
    bytes > 0 && bytes <= window
  }
}
