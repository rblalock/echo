import EchoWire
import Foundation
import Testing

struct HelloTests {
  @Test("a hello of another version is read only as far as its version")
  func otherVersion() {
    let other = WireVersion.current + 1
    let body = Data("ECHO".utf8) + Data([UInt8(other), 0, 0xFF])
    #expect(throws: WireError.otherVersion(other)) {
      try ControlMessage.decode(kind: 1, body: body)
    }
  }

  @Test("a first message that doesn't start with Echo's bytes is refused")
  func notEcho() {
    #expect(throws: WireError.notEcho) {
      try ControlMessage.decode(kind: 2, body: Data("HTTP/1.1".utf8))
    }
  }
}
