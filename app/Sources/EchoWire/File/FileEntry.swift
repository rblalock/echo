/// One item of a transfer, from the sender: a file, whose bytes follow as data until its size is reached, a folder,
/// or a link. A folder's entry comes before anything inside it.
public struct FileEntry: WireMessage {
  static let kind: UInt8 = 4

  /// Where it goes, inside the folder the transfer lands in.
  public let path: WirePath
  /// When it last changed, in seconds since 1970.
  public let changed: UInt64
  /// What it is.
  public let item: FileItem

  /// Creates an entry; nil for a link that would climb out of what was sent, so one can't be put in a message.
  ///
  /// - Parameters:
  ///   - path: Where it goes.
  ///   - changed: When it last changed, in seconds since 1970.
  ///   - item: What it is.
  public init?(path: WirePath, changed: UInt64, item: FileItem) {
    guard Self.staysInside(item, from: path) else {
      return nil
    }
    self.path = path
    self.changed = changed
    self.item = item
  }

  init(from reader: inout ByteReader) throws(WireError) {
    let what = try reader.u8()
    let runs = try reader.flag()
    changed = try reader.u64()
    let size = try reader.u64()
    path = try WirePath(from: &reader)
    switch what {
    case 1:
      item = .file(size: size, runs: runs)
    case 2 where !runs && size == 0:
      item = .folder
    case 3 where !runs && size == 0:
      item = .link(up: try reader.u8(), path: try WirePath(from: &reader))
    default:
      throw .unknownValue
    }
    guard Self.staysInside(item, from: path) else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    switch item {
    case .file(let size, let runs):
      writer.u8(1)
      writer.flag(runs)
      writer.u64(changed)
      writer.u64(size)
      path.write(to: &writer)
    case .folder:
      writer.u8(2)
      writer.flag(false)
      writer.u64(changed)
      writer.u64(0)
      path.write(to: &writer)
    case .link(let up, let target):
      writer.u8(3)
      writer.flag(false)
      writer.u64(changed)
      writer.u64(0)
      path.write(to: &writer)
      writer.u8(up)
      target.write(to: &writer)
    }
  }

  // A link climbs from its own folder, one part above it, at most to the folder the transfer lands in.
  private static func staysInside(_ item: FileItem, from path: WirePath) -> Bool {
    guard case .link(let up, _) = item else {
      return true
    }
    return Int(up) < path.parts.count
  }
}
