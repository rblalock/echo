/// The shared Mac's displays, main display first, sent at the start and whenever they change.
public struct Displays: WireMessage {
  static let kind: UInt8 = 7
  /// The most displays a list holds: macOS drives a handful, and 16 keeps the message far under the lane's limit.
  public static let most = 16

  /// The displays.
  public let list: [DisplayInfo]

  /// Creates the list of the first 16 displays, which is every display a Mac has.
  ///
  /// - Parameter list: The displays, main display first.
  public init(firstOf list: [DisplayInfo]) {
    self.list = Array(list.prefix(Self.most))
  }

  init(from reader: inout ByteReader) throws(WireError) {
    let count = Int(try reader.u8())
    guard count <= Self.most else {
      throw .unknownValue
    }
    var list: [DisplayInfo] = []
    for _ in 0..<count {
      list.append(try DisplayInfo(from: &reader))
    }
    self.list = list
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(UInt8(list.count))
    for display in list {
      display.write(to: &writer)
    }
  }
}
