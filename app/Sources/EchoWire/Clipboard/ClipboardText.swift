import Foundation

/// Text copied on one Mac, for the other's clipboard: from the shared Mac on the control lane, from the viewer on the
/// input lane, where it goes before the ⌘V it is pasted with. The same kind on both lanes.
public struct ClipboardText: WireMessage {
  static let kind: UInt8 = 32
  /// The most text sent, in bytes of UTF-8.
  public static let longest = 256 * 1024

  /// The text.
  public let text: String

  /// Text to send; nil when it is longer than ``longest``.
  ///
  /// - Parameter text: The text.
  public init?(_ text: String) {
    guard text.utf8.count <= Self.longest else {
      return nil
    }
    self.text = text
  }

  var capacity: Int {
    Framing.headerSize + 4 + text.utf8.count
  }

  init(from reader: inout ByteReader) throws(WireError) {
    let length = Int(try reader.u32())
    guard length <= Self.longest else {
      throw .tooLong(length)
    }
    guard let text = String(validating: try reader.bytes(length), as: UTF8.self) else {
      throw .notText
    }
    self.text = text
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(UInt32(text.utf8.count))
    writer.utf8(text)
  }
}
