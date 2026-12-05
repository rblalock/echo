import EchoWire
import Testing

@testable import EchoViewer

struct ClockAlignmentTests {
  @Test("the other Mac's clock offset comes from the probe that travelled fastest")
  func fastestDecides() {
    var clocks = ClockAlignment()
    // The other clock is 5,000 ahead; this probe took 100 each way.
    clocks.add(ClockSample(ClockReply(id: 1, sent: 1_000, received: 6_100, replied: 6_100), back: 1_200))
    // A slow probe whose trip back took 900 more: its offset would be off by 450.
    clocks.add(ClockSample(ClockReply(id: 2, sent: 2_000, received: 7_100, replied: 7_100), back: 3_100))
    #expect(clocks.offset == 5_000)
  }

  @Test("a clock behind this one gives a negative offset")
  func behind() {
    var clocks = ClockAlignment()
    clocks.add(ClockSample(ClockReply(id: 1, sent: 10_000, received: 5_100, replied: 5_100), back: 10_200))
    // The other clock read 5,100 at the midpoint of a trip this clock saw from 10,000 to 10,200.
    #expect(clocks.offset == -5_000)
  }

  @Test("the round trip shown is the typical one, not the luckiest")
  func typical() {
    var clocks = ClockAlignment()
    for back in [100, 5_000, 110, 9_000, 105] {
      clocks.add(ClockSample(ClockReply(id: 0, sent: 0, received: 0, replied: 0), back: UInt64(back)))
    }
    #expect(clocks.roundTrip == .nanoseconds(110))
  }

  @Test("only the last 60 probes count, so a path that changed is followed")
  func kept() {
    var clocks = ClockAlignment()
    clocks.add(ClockSample(ClockReply(id: 0, sent: 0, received: 0, replied: 0), back: 1))
    for _ in 0..<60 {
      clocks.add(ClockSample(ClockReply(id: 0, sent: 0, received: 0, replied: 0), back: 1_000))
    }
    #expect(clocks.roundTrip == .nanoseconds(1_000))
  }
}
