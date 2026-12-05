/// A place inside the folder a transfer lands in, as its parts: one to 32 of them, each a `text` that isn't empty,
/// `.` or `..` and holds no `/`. So a path can only name something inside the folder it is read against: there is no
/// way to write one that leaves it.
public struct WirePath: Sendable, Hashable {
  /// The most parts a path has: deeper than any folder a person drops.
  public static let longest = 32

  /// The names from the top of what was sent down to the item, each as it may be sent and shown.
  public let parts: [String]

  /// A path of these names, each with what text can't hold dropped, as on its way; nil when there are none or more
  /// than ``longest``, or when one is then empty, `.` or `..`, or holds `/`.
  ///
  /// - Parameter parts: The names from the top down.
  public init?(_ parts: [String]) {
    let fitted = parts.map(WireText.fitted)
    guard Self.isAllowed(fitted) else {
      return nil
    }
    self.parts = fitted
  }

  init(from reader: inout ByteReader) throws(WireError) {
    let count = Int(try reader.u8())
    guard count <= Self.longest else {
      throw .unknownValue
    }
    var parts: [String] = []
    for _ in 0..<count {
      parts.append(try reader.text())
    }
    guard Self.isAllowed(parts) else {
      throw .unknownValue
    }
    self.parts = parts
  }

  func write(to writer: inout ByteWriter) {
    writer.u8(UInt8(parts.count))
    for part in parts {
      writer.text(part)
    }
  }

  private static func isAllowed(_ parts: [String]) -> Bool {
    !parts.isEmpty && parts.count <= longest && parts.allSatisfy(isAllowed)
  }

  /// Whether a name may be one part of a path: byte for byte, as the file system reads a path, since strings compare
  /// by characters, and a `/` with a mark after it is one character that isn't "/", though its byte still splits the
  /// path there.
  ///
  /// - Parameter part: The name, as it may be sent.
  /// - Returns: Whether it isn't empty, `.` or `..`, and holds no `/`.
  static func isAllowed(_ part: String) -> Bool {
    let bytes = Array(part.utf8)
    return !bytes.isEmpty && bytes != Array(".".utf8) && bytes != Array("..".utf8)
      && !bytes.contains(UInt8(ascii: "/"))
  }
}
