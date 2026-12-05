import Foundation

/// Writes a message's fields in order, little-endian.
struct ByteWriter {
  private(set) var data: Data

  init(capacity: Int) {
    data = Data(capacity: capacity)
  }

  mutating func u8(_ value: UInt8) {
    data.append(value)
  }

  mutating func u16(_ value: UInt16) {
    integer(UInt64(value), width: 2)
  }

  mutating func u32(_ value: UInt32) {
    integer(UInt64(value), width: 4)
  }

  mutating func u64(_ value: UInt64) {
    integer(value, width: 8)
  }

  mutating func s32(_ value: Int32) {
    u32(UInt32(bitPattern: value))
  }

  mutating func flag(_ value: Bool) {
    u8(value ? 1 : 0)
  }

  mutating func bytes(_ bytes: Data) {
    data.append(bytes)
  }

  /// UTF-8, with no length before it and no copy on the way.
  mutating func utf8(_ text: String) {
    data.append(contentsOf: text.utf8)
  }

  /// Text as ``WireText`` makes it fit: a byte of length, then UTF-8.
  mutating func text(_ text: String) {
    let utf8 = Data(WireText.fitted(text).utf8)
    u8(UInt8(utf8.count))
    data.append(utf8)
  }

  mutating func setU32(_ value: UInt32, at offset: Int) {
    for index in 0..<4 {
      data[data.startIndex + offset + index] = UInt8(truncatingIfNeeded: value >> (8 * index))
    }
  }

  private mutating func integer(_ value: UInt64, width: Int) {
    for index in 0..<width {
      data.append(UInt8(truncatingIfNeeded: value >> (8 * index)))
    }
  }
}
