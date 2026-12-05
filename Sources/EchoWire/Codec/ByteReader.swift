import Foundation

/// Reads a message's fields in order, little-endian, failing at the first one that isn't there.
struct ByteReader {
  private let data: Data
  private var offset: Data.Index

  init(_ data: Data) {
    self.data = data
    offset = data.startIndex
  }

  mutating func u8() throws(WireError) -> UInt8 {
    guard offset < data.endIndex else {
      throw .truncated
    }
    defer { offset += 1 }
    return data[offset]
  }

  mutating func u16() throws(WireError) -> UInt16 {
    UInt16(truncatingIfNeeded: try integer(2))
  }

  mutating func u32() throws(WireError) -> UInt32 {
    UInt32(truncatingIfNeeded: try integer(4))
  }

  mutating func u64() throws(WireError) -> UInt64 {
    try integer(8)
  }

  mutating func s32() throws(WireError) -> Int32 {
    Int32(bitPattern: try u32())
  }

  mutating func flag() throws(WireError) -> Bool {
    switch try u8() {
    case 0: false
    case 1: true
    default: throw .unknownValue
    }
  }

  /// `count` bytes, sharing the message's storage.
  mutating func bytes(_ count: Int) throws(WireError) -> Data {
    guard count >= 0, data.endIndex - offset >= count else {
      throw .truncated
    }
    defer { offset += count }
    return data[offset..<offset + count]
  }

  mutating func text() throws(WireError) -> String {
    let length = Int(try u8())
    guard let text = String(validating: try bytes(length), as: UTF8.self), WireText.isReadable(text) else {
      throw .notText
    }
    return text
  }

  /// Everything left, sharing the message's storage.
  mutating func rest() -> Data {
    defer { offset = data.endIndex }
    return data[offset...]
  }

  func finish() throws(WireError) {
    guard offset == data.endIndex else {
      throw .leftover(data.endIndex - offset)
    }
  }

  private mutating func integer(_ width: Int) throws(WireError) -> UInt64 {
    let bytes = try bytes(width)
    var value: UInt64 = 0
    for (index, byte) in bytes.enumerated() {
      value |= UInt64(byte) << (8 * index)
    }
    return value
  }
}
