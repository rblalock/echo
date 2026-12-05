/// One item at the top of a drag the shared Mac offers: a file or a folder, by its name alone, which is one part of a
/// path, as the item's entry at the top of the transfer will be.
public struct DragItem: Sendable, Equatable {
  /// What the item is.
  public enum Kind: UInt8, Sendable {
    /// A file.
    case file = 1
    /// A folder, an app or a package: anything that goes as a folder, with what is inside it.
    case folder = 2
  }

  /// A file or a folder.
  public let kind: Kind
  /// Its name, as it may be sent and shown.
  public let name: String

  /// Creates an item; nil for a name that, as it may be sent, is empty, `.` or `..`, or holds `/`.
  ///
  /// - Parameters:
  ///   - kind: A file or a folder.
  ///   - name: Its name.
  public init?(_ kind: Kind, named name: String) {
    let fitted = WireText.fitted(name)
    guard WirePath.isAllowed(fitted) else {
      return nil
    }
    self.kind = kind
    self.name = fitted
  }

  init(from reader: inout ByteReader) throws(WireError) {
    guard let kind = Kind(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    let name = try reader.text()
    guard WirePath.isAllowed(name) else {
      throw .unknownValue
    }
    self.kind = kind
    self.name = name
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(kind.rawValue)
    writer.text(name)
  }
}
