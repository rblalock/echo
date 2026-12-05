/// The sender's first message of a transfer: why, where, and how much is coming. It waits for an accept or a refusal.
public struct FileOffer: WireMessage {
  static let kind: UInt8 = 1
  /// The most items one transfer carries: a project folder with its dependencies, and no more.
  public static let mostItems: UInt32 = 100_000

  /// Why the files are offered.
  public let purpose: FilePurpose
  /// Where they were dropped, across the shown display from the left, 0 to 65535 as a pointer's; 0 unless dropped.
  public let x: UInt16
  /// Where they were dropped, down the shown display from the top, 0 to 65535 as a pointer's; 0 unless dropped.
  public let y: UInt16
  /// Every file, folder and link to come, at every depth.
  public let items: UInt32
  /// The bytes of every file to come.
  public let bytes: UInt64
  /// The first item's name, as it may be sent and shown.
  public let name: String

  /// Creates an offer; nil when it names no items or more than ``mostItems``, a picture of more than one, or a point
  /// for files that weren't dropped.
  ///
  /// - Parameters:
  ///   - purpose: Why the files are offered.
  ///   - x: Where they were dropped, across; 0 unless dropped.
  ///   - y: Where they were dropped, down; 0 unless dropped.
  ///   - items: Every item to come.
  ///   - bytes: The bytes of every file to come.
  ///   - name: The first item's name.
  public init?(purpose: FilePurpose, x: UInt16 = 0, y: UInt16 = 0, items: UInt32, bytes: UInt64, name: String) {
    guard Self.isAllowed(purpose, x: x, y: y, items: items) else {
      return nil
    }
    self.purpose = purpose
    self.x = x
    self.y = y
    self.items = items
    self.bytes = bytes
    self.name = WireText.fitted(name)
  }

  init(from reader: inout ByteReader) throws(WireError) {
    guard let purpose = FilePurpose(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    self.purpose = purpose
    x = try reader.u16()
    y = try reader.u16()
    items = try reader.u32()
    bytes = try reader.u64()
    name = try reader.text()
    guard Self.isAllowed(purpose, x: x, y: y, items: items) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(purpose.rawValue)
    writer.u16(x)
    writer.u16(y)
    writer.u32(items)
    writer.u64(bytes)
    writer.text(name)
  }

  private static func isAllowed(_ purpose: FilePurpose, x: UInt16, y: UInt16, items: UInt32) -> Bool {
    let counted = purpose == .pastedPicture ? items == 1 : items > 0 && items <= mostItems
    return counted && (purpose == .dropped || x == 0 && y == 0)
  }
}
