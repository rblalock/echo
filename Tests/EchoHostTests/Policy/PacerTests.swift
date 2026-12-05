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

  @Test("acknowledgements time the link by what the viewer received, on its clock, as frames left")
  func timesTheLink() {
    var pacer = Pacer()
    for id: UInt32 in 0..<16 {
      let sent = UInt64(id) * 10 * millisecond
      pacer.sent(id, bytes: 30_000, at: sent)
      pacer.acknowledged(id, received: 5_000 * millisecond + sent, at: sent + 20 * millisecond)
    }
    #expect(pacer.link.delivered == 3_000_000)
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
    pacer.probed(80 * millisecond, oneWay: 0, at: 1)
    // 800 KB/s over 40 ms and the 80 ms round trip: 96 KB.
    #expect(pacer.mayEncode(66_000, at: 2))
    #expect(!pacer.mayEncode(67_000, at: 2))
  }

  @Test("the window spans the round trip probes usually take, the least with the path's swing, up to 200 ms")
  func usualRoundTrip() {
    var swinging = Pacer()
    var swingingFar = Pacer()
    for index: UInt64 in 0..<20 {
      // A radio's swing: one probe in five on the path's least, 5 ms, the rest 105 ms; or 505 ms, beyond the cap.
      let near = index % 5 == 0 ? 5 * millisecond : 105 * millisecond
      let far = index % 5 == 0 ? 5 * millisecond : 505 * millisecond
      swinging.probed(near, oneWay: 0, at: index * 250 * millisecond)
      swingingFar.probed(far, oneWay: 0, at: index * 250 * millisecond)
    }
    swinging.sent(1, bytes: 30_000, at: 0)
    swingingFar.sent(1, bytes: 30_000, at: 0)
    // 800 KB/s over 40 ms and the usual 105 ms: 116 KB; at most over 40 ms and 200 ms: 192 KB.
    #expect(swinging.mayEncode(86_000, at: 1))
    #expect(!swinging.mayEncode(87_000, at: 1))
    #expect(swingingFar.mayEncode(162_000, at: 1))
    #expect(!swingingFar.mayEncode(163_000, at: 1))
  }

  @Test("once frames wait in a queue of this Mac's, the window spans only the least round trip")
  func queueShrinksWindow() {
    var pacer = Pacer()
    for index: UInt64 in 0..<20 {
      let trip = index % 5 == 0 ? 5 * millisecond : 105 * millisecond
      pacer.probed(trip, oneWay: 10 * millisecond, at: index * millisecond)
    }
    // Four frames 30 ms later than the path's least, each behind another.
    for id: UInt32 in 1...5 {
      pacer.sent(id, bytes: 1_000, at: UInt64(id) * 10 * millisecond)
    }
    for id: UInt32 in 1...4 {
      let sent = UInt64(id) * 10 * millisecond
      pacer.acknowledged(id, received: sent + 40 * millisecond, at: sent + 45 * millisecond)
    }
    #expect(!pacer.link.hasRoom)
    // 800 KB/s over 40 ms and the least 5 ms: 36 KB, the 1 KB still out among it.
    #expect(pacer.mayEncode(35_000, at: 100 * millisecond))
    #expect(!pacer.mayEncode(35_001, at: 100 * millisecond))
  }

  @Test("while the link is probed, a frame larger than the window may go behind one no larger than itself")
  func probingFloor() {
    var pacer = Pacer()
    for id: UInt32 in 0..<16 {
      let sent = UInt64(id) * 10 * millisecond
      pacer.sent(id, bytes: 30_000, at: sent)
      pacer.acknowledged(id, received: 5_000 * millisecond + sent, at: sent + 20 * millisecond)
    }
    #expect(pacer.link.isProbing)
    pacer.sent(16, bytes: 400_000, at: 200 * millisecond)
    #expect(pacer.mayEncode(400_000, at: 201 * millisecond))
    #expect(!pacer.mayEncode(399_000, at: 201 * millisecond))
  }

  @Test("frames gone overdue still count as ahead of new ones, and their late acknowledgements still show the queue")
  func overdueStillTeaches() {
    var pacer = Pacer()
    pacer.probed(20 * millisecond, oneWay: 10 * millisecond, at: 0)
    for id: UInt32 in 1...5 {
      pacer.sent(id, bytes: 1_000, at: UInt64(id) * 10 * millisecond)
    }
    // A sixth leaves once the five are overdue, behind them on the wire.
    let sixth = 1_100 * millisecond
    pacer.sent(6, bytes: 1_000, at: sixth)
    // The five come in together over a second late, then the sixth 150 ms late: a queue, the sixth behind others.
    for id: UInt32 in 1...5 {
      let sent = UInt64(id) * 10 * millisecond
      pacer.acknowledged(id, received: sent + 1_150 * millisecond, at: 1_200 * millisecond)
    }
    pacer.acknowledged(6, received: sixth + 150 * millisecond, at: 1_300 * millisecond)
    #expect(pacer.link.cuts == 1)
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

  @Test("frames out on a link the viewer left count no more, nor its stall, and what was learned of the link holds")
  func linkChanged() {
    var pacer = Pacer()
    pacer.sent(1, bytes: 50_000, at: 0)
    pacer.sent(2, bytes: 50_000, at: 2 * Pacer.overdue)
    let rate = pacer.link.bytesPerSecond
    #expect(pacer.stalledSince(at: 2 * Pacer.overdue) != nil)
    pacer.linkChanged()
    #expect(pacer.stalledSince(at: 2 * Pacer.overdue) == nil)
    #expect(pacer.inFlight(at: 2 * Pacer.overdue) == 0)
    #expect(pacer.link.bytesPerSecond == rate)
  }
}
