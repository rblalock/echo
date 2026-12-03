import Foundation
import Testing

@testable import EchoWire

struct FrameAckTests {
  @Test("a frame acknowledgement whose reserved times aren't zero is refused")
  func reservedTimes() throws {
    let bytes = InputMessage.frameAck(FrameAck(id: 1, received: 2))
      .encoded()
    var body = bytes.dropFirst(Framing.headerSize)
    #expect(try InputMessage.decode(kind: FrameAck.kind, body: body) == .frameAck(FrameAck(id: 1, received: 2)))
    // After the ID and the arrival time: the first reserved time.
    body[body.startIndex + 12] = 1
    #expect(throws: WireError.unknownValue) {
      try InputMessage.decode(kind: FrameAck.kind, body: body)
    }
  }
}
