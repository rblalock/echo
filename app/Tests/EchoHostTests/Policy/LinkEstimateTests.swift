import Testing

@testable import EchoHost

struct LinkEstimateTests {
  private static let millisecond: UInt64 = 1_000_000
  private static let base = 20 * millisecond

  private static func frame(
    _ bytes: Int,
    delay: UInt64,
    trip: UInt64 = 0,
    ahead: Int = 0,
    gap: UInt64? = nil
  ) -> Delivery {
    Delivery(bytes: bytes, ahead: ahead, trip: trip, delay: delay, gap: gap)
  }

  @Test("before anything is measured the link is assumed slow, and it learns from frames that followed each other")
  func learns() {
    var link = LinkEstimate()
    #expect(link.bytesPerSecond == LinkEstimate.starting)
    link.add(Self.frame(300_000, delay: 10 * Self.millisecond, gap: 100 * Self.millisecond), base: nil, at: 1_000)
    #expect(link.bytesPerSecond == 3_000_000)
  }

  @Test("one frame alone times the link by its trip beyond the path's round trip, as on a fast local network")
  func learnsAlone() {
    var link = LinkEstimate()
    let trip = Self.base + 6 * Self.millisecond
    link.add(Self.frame(300_000, delay: 10 * Self.millisecond, trip: trip), base: Self.base, at: 1_000)
    #expect(link.bytesPerSecond == 50_000_000)
  }

  @Test("a frame that waited behind others, or a small one, teaches nothing about the rate")
  func unmeasurable() {
    var link = LinkEstimate()
    let trip = Self.base + 6 * Self.millisecond
    link.add(Self.frame(300_000, delay: 10 * Self.millisecond, trip: trip, ahead: 50_000), base: Self.base, at: 1_000)
    link.add(Self.frame(2_000, delay: 10 * Self.millisecond, trip: trip), base: Self.base, at: 2_000)
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("frames waiting in a queue, four in a row, cut the rate once a round trip, never below the floor")
  func queueCuts() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, at: 0)
    for step: UInt64 in 1...6 {
      link.add(Self.frame(1_000, delay: 80 * Self.millisecond), base: Self.base, at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond < LinkEstimate.starting)
    var floor = LinkEstimate()
    floor.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, at: 0)
    for step: UInt64 in 1...9 {
      floor.add(Self.frame(1_000, delay: 80 * Self.millisecond), base: Self.base, at: step * 100 * Self.millisecond)
    }
    #expect(floor.bytesPerSecond == LinkEstimate.rates.lowerBound)
  }

  @Test("one frame held up by jitter among quick ones cuts nothing")
  func jitter() {
    var link = LinkEstimate()
    for step: UInt64 in 0..<40 {
      let delay = (step % 3 == 0 ? 120 : 10) * Self.millisecond
      link.add(Self.frame(1_000, delay: delay), base: Self.base, at: step * 50 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("delays that wrap around zero across the two clocks are judged by their difference")
  func wrapped() {
    let below = UInt64.max - 20 * Self.millisecond
    var steady = LinkEstimate()
    for step: UInt64 in 0..<20 {
      steady.add(
        Self.frame(1_000, delay: below &+ step % 2 * Self.millisecond),
        base: Self.base,
        at: step * Self.millisecond
      )
    }
    #expect(steady.bytesPerSecond == LinkEstimate.starting)
    var queued = LinkEstimate()
    queued.add(Self.frame(1_000, delay: below), base: Self.base, at: 0)
    for step: UInt64 in 1...6 {
      queued.add(
        Self.frame(1_000, delay: below &+ 70 * Self.millisecond),
        base: Self.base,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(queued.bytesPerSecond < LinkEstimate.starting)
  }

  @Test("frames late for over a second in a row are a slower path, or a clock that jumped: the rate comes back")
  func newPath() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, at: 0)
    for step: UInt64 in 1...30 {
      link.add(Self.frame(1_000, delay: 120 * Self.millisecond), base: Self.base, at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("once frames stop waiting, a cut rate comes back within about a second")
  func recovers() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, at: 0)
    for step: UInt64 in 1...4 {
      link.add(Self.frame(1_000, delay: 80 * Self.millisecond), base: Self.base, at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond < LinkEstimate.starting)
    for step: UInt64 in 5...15 {
      link.add(Self.frame(1_000, delay: 11 * Self.millisecond), base: Self.base, at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("the least path delay is forgotten after ten seconds, so later delays are judged against the path as it is now")
  func pathRenewed() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, at: 0)
    for step: UInt64 in 1...11 {
      link.add(Self.frame(1_000, delay: 30 * Self.millisecond), base: Self.base, at: step * 1_000 * Self.millisecond)
    }
    for step: UInt64 in 1...4 {
      let at = (11_000 + step * 100) * Self.millisecond
      link.add(Self.frame(1_000, delay: 60 * Self.millisecond), base: Self.base, at: at)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("one squeezed arrival among a few samples doesn't set the rate alone")
  func squeezed() {
    var link = LinkEstimate()
    for step: UInt64 in 0..<4 {
      link.add(Self.frame(30_000, delay: 10 * Self.millisecond, gap: 10 * Self.millisecond), base: nil, at: step)
    }
    link.add(Self.frame(30_000, delay: 10 * Self.millisecond, gap: Self.millisecond + 500_000), base: nil, at: 5)
    #expect(link.bytesPerSecond == 3_000_000)
  }

  @Test("a long frame, timed at a rate believed too low, never sets the path delay the rest are judged against")
  func longFrameNotQuickest() {
    var link = LinkEstimate()
    // Known: 10 ms. A 300 KB frame at 800 KB/s would take 375 ms, so its path reads far too short, and is ignored.
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, at: 0)
    link.add(Self.frame(300_000, delay: 40 * Self.millisecond), base: Self.base, at: 100 * Self.millisecond)
    for step: UInt64 in 2...6 {
      link.add(Self.frame(1_000, delay: 12 * Self.millisecond), base: Self.base, at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond >= LinkEstimate.starting)
  }

  @Test("a frame too quick to time raises the rate at most double, so a fast link is climbed and jitter can't swing it")
  func quickDoubles() {
    var link = LinkEstimate()
    let trip = Self.base + 500_000
    link.add(Self.frame(300_000, delay: 10 * Self.millisecond, trip: trip), base: Self.base, at: 1_000)
    #expect(link.bytesPerSecond == 2 * LinkEstimate.starting)
  }
}
