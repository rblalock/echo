import EchoWire
import Testing

@testable import EchoViewer

struct ClockSampleTests {
  @Test("the round trip leaves out the time the other Mac took to reply, whatever its clock reads")
  func roundTrip() {
    let reply = ClockReply(id: 1, sent: 1_000, received: 900_000, replied: 900_300)
    #expect(ClockSample(reply, back: 2_000).roundTrip == .nanoseconds(700))
  }
}
