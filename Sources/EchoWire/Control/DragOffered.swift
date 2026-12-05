/// The files a drag on the shared Mac carries, offered as the pointer left the picture with the press that began it:
/// their names alone, for the viewer to start a drag of its own. They come only once the viewer fetches them by the
/// offer's number, as the viewer takes the drop. One offer stands at a time: a newer one, a drag or a copy, takes the
/// place of the one before.
public struct DragOffered: WireMessage {
  static let kind: UInt8 = 19
  /// The most items at the top of a drag that are offered: more is rare, and each costs a name on the lane.
  public static let mostItems = 64

  /// The offer's number, counted with ``FilesOffered``'s; what a fetch names.
  public let id: UInt32
  /// The items at the top of the drag, in the order it names them.
  public let items: [DragItem]

  /// Creates an offer; nil for number 0, no items, or more than ``mostItems``.
  ///
  /// - Parameters:
  ///   - id: The offer's number.
  ///   - items: The items at the top of the drag.
  public init?(id: UInt32, items: [DragItem]) {
    guard Self.isAllowed(id: id, count: items.count) else {
      return nil
    }
    self.id = id
    self.items = items
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    let count = Int(try reader.u8())
    guard Self.isAllowed(id: id, count: count) else {
      throw .unknownValue
    }
    var items: [DragItem] = []
    for _ in 0..<count {
      items.append(try DragItem(from: &reader))
    }
    self.items = items
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.u8(UInt8(items.count))
    for item in items {
      item.write(to: &writer)
    }
  }

  private static func isAllowed(id: UInt32, count: Int) -> Bool {
    id > 0 && count >= 1 && count <= mostItems
  }
}
