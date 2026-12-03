import Testing

@testable import EchoHost

struct PacerTests {
  private let millisecond: UInt64 = 1_000_000

  @Test("a frame may go when none is out, and more only while the new one fits in about 40 ms of the link")
  func window() {
    var pacer = Pacer()
    #expect(pacer.mayEncode(1_000_000, at: 0))
    pacer.sent(1, bytes: 20_000, at: 0)
    #expect(pacer.mayEncode(12_000, at: 1))
    #expect(!pacer.mayEncode(13_000, at: 1))
    pacer.acknowledged(1, received: 5 * millisecond, at: 10 * millisecond)
    #expect(pacer.mayEncode(40_000, at: 10 * millisecond))
  }

  @Test("a frame never acknowledged stops counting after a second, and says when that will be")
  func overdue() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 1_000_000, at: 0)
    #expect(pacer.nextOverdue(after: 0) == Pacer.overdue)
    #expect(!pacer.mayEncode(10_000, at: 500 * millisecond))
    #expect(pacer.mayEncode(10_000, at: Pacer.overdue + 1))
  }

  @Test("with one frame already overdue and another still out, the wake-up is the next one's, never a moment past")
  func overdueNeverPast() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 10_000, at: 0)
    pacer.sent(2, bytes: 35_000, at: 200 * millisecond)
    let now = Pacer.overdue + 100 * millisecond
    #expect(pacer.nextOverdue(after: now) == 200 * millisecond + Pacer.overdue)
  }

  @Test("an acknowledgement for a frame not on its way changes nothing")
  func unknown() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 1_000, at: 0)
    pacer.acknowledged(9, received: 0, at: 10)
    #expect(pacer.inFlight(at: 10) == 1_000)
  }

  @Test("two arrivals time the link only when the second frame was already out as the first arrived")
  func busy() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 300_000, at: 0)
    pacer.sent(2, bytes: 300_000, at: 1)
    pacer.acknowledged(1, received: 1_000 * millisecond, at: 50 * millisecond)
    pacer.acknowledged(2, received: 1_100 * millisecond, at: 150 * millisecond)
    #expect(pacer.link.bytesPerSecond == 3_000_000)
    pacer.sent(3, bytes: 300_000, at: 400 * millisecond)
    pacer.acknowledged(3, received: 1_500 * millisecond, at: 450 * millisecond)
    #expect(pacer.link.bytesPerSecond == 3_000_000)
  }

  @Test("a frame that never left stops counting")
  func dropped() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 50_000, at: 0)
    pacer.dropped(1)
    #expect(pacer.inFlight(at: 1) == 0)
  }

  @Test("once a probe has timed the round trip, the window grows by it, so a long link keeps frames arriving")
  func roundTripWidens() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 30_000, at: 0)
    #expect(!pacer.mayEncode(5_000, at: 1))
    pacer.probed(80 * millisecond, at: 1)
    // 800 KB/s over 40 ms and the 80 ms round trip: 96 KB.
    #expect(pacer.mayEncode(66_000, at: 2))
    #expect(!pacer.mayEncode(67_000, at: 2))
  }

  @Test("an acknowledgement that comes after its frame went overdue teaches the link nothing")
  func overdueTeachesNothing() {
    var pacer = Pacer()
    pacer.probed(20 * millisecond, at: 0)
    pacer.sent(1, bytes: 300_000, at: 0)
    let late = Pacer.overdue + 3_000 * millisecond
    pacer.acknowledged(1, received: late, at: late)
    #expect(pacer.link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("once a frame has gone overdue, frames go into the stalled link one at a time until one is acknowledged")
  func stalledOneAtATime() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 1_000, at: 0)
    let later = Pacer.overdue + 100 * millisecond
    #expect(pacer.mayEncode(1_000, at: later))
    pacer.sent(2, bytes: 1_000, at: later)
    #expect(!pacer.mayEncode(1_000, at: later + 1))
    pacer.acknowledged(2, received: later + 5 * millisecond, at: later + 10 * millisecond)
    pacer.sent(3, bytes: 1_000, at: later + 11 * millisecond)
    #expect(pacer.mayEncode(1_000, at: later + 12 * millisecond))
  }

  @Test("a typed letter goes behind a large frame on its way, two at most, so it never waits for it")
  func smallGoesBehind() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 300_000, at: 0)
    #expect(pacer.mayEncode(3_000, at: 1))
    pacer.sent(2, bytes: 3_000, at: 1)
    pacer.sent(3, bytes: 3_000, at: 2)
    #expect(!pacer.mayEncode(3_000, at: 3))
    #expect(!pacer.mayEncode(5_000, at: 3))
  }
}
