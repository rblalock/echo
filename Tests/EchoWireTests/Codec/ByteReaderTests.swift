import Foundation
import Testing

@testable import EchoWire

struct ByteReaderTests {
  @Test("a body with bytes after its last field is refused")
  func leftover() {
    #expect(throws: WireError.leftover(1)) {
      try ControlMessage.decode(kind: KeyFrameRequest.kind, body: Data([1, 0, 0, 0, 9]))
    }
  }

  @Test("a body that ends inside a field is refused")
  func truncated() {
    #expect(throws: WireError.truncated) {
      try ControlMessage.decode(kind: ClockProbe.kind, body: Data([9, 0, 0, 0, 1]))
    }
  }

  @Test("text reads back byte for byte, and an invisible mark such as a byte order mark is refused")
  func exactText() throws {
    var plain = ByteReader(Data([2, 0xC3, 0xA9]))
    #expect(try plain.text() == "é")
    var reader = ByteReader(Data([4, 0xEF, 0xBB, 0xBF, 0x41]))
    #expect(throws: WireError.notText) {
      try reader.text()
    }
  }

  @Test(
    "text that isn't UTF-8, or holds control, direction, invisible or line-breaking characters, is refused",
    arguments: [
      Data([0xC3, 0x28]), Data("a\nb".utf8), Data("evil\u{202E}txt".utf8), Data("a\u{2028}b".utf8),
      Data("a\u{2029}b".utf8), Data("a\u{200F}b".utf8), Data("a\u{061C}b".utf8), Data("a\u{200D}b".utf8),
    ]
  )
  func unreadableText(_ bytes: Data) {
    var reader = ByteReader(Data([UInt8(bytes.count)]) + bytes)
    #expect(throws: WireError.notText) {
      try reader.text()
    }
  }
}
