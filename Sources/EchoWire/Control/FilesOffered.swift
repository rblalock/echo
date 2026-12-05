/// What was copied on the shared Mac since the session began, files or a picture, offered as the viewer lets go: it
/// comes only once the viewer fetches it by its number. A newer offer takes the place of the one before.
public struct FilesOffered: WireMessage {
  static let kind: UInt8 = 18

  /// The offer's number, from 1, counted up in the session; what a fetch names.
  public let id: UInt32
  /// Copied files, or a copied picture.
  public let purpose: FilePurpose
  /// Every file, folder and link offered, at every depth; one for a picture.
  public let items: UInt32
  /// The bytes of every file offered.
  public let bytes: UInt64
  /// The first item's name, as it may be sent and shown.
  public let name: String

  /// Creates an offer; nil for number 0, a purpose other than copied files or a picture, no items or more than
  /// ``FileOffer/mostItems``, or a picture of more than one item.
  ///
  /// - Parameters:
  ///   - id: The offer's number.
  ///   - purpose: Copied files, or a copied picture.
  ///   - items: Every item offered.
  ///   - bytes: The bytes of every file offered.
  ///   - name: The first item's name.
  public init?(id: UInt32, purpose: FilePurpose, items: UInt32, bytes: UInt64, name: String) {
    guard Self.isAllowed(id: id, purpose: purpose, items: items) else {
      return nil
    }
    self.id = id
    self.purpose = purpose
    self.items = items
    self.bytes = bytes
    self.name = WireText.fitted(name)
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    guard let purpose = FilePurpose(rawValue: try reader.u8()) else {
      throw .unknownValue
    }
    self.purpose = purpose
    items = try reader.u32()
    bytes = try reader.u64()
    name = try reader.text()
    guard Self.isAllowed(id: id, purpose: purpose, items: items) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.u8(purpose.rawValue)
    writer.u32(items)
    writer.u64(bytes)
    writer.text(name)
  }

  private static func isAllowed(id: UInt32, purpose: FilePurpose, items: UInt32) -> Bool {
    switch purpose {
    case .dropped, .dragged: false
    case .pastedFiles: id > 0 && items > 0 && items <= FileOffer.mostItems
    case .pastedPicture: id > 0 && items == 1
    }
  }
}
