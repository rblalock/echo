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
    link.add(
      Self.frame(300_000, delay: 10 * Self.millisecond, gap: 100 * Self.millisecond),
      base: nil,
      jitter: 0,
      at: 1_000
    )
    #expect(link.bytesPerSecond == 3_000_000)
  }

  @Test("one frame alone times the link by its trip beyond the path's round trip, as on a fast local network")
  func learnsAlone() {
    var link = LinkEstimate()
    let trip = Self.base + 6 * Self.millisecond
    link.add(Self.frame(300_000, delay: 10 * Self.millisecond, trip: trip), base: Self.base, jitter: 0, at: 1_000)
    #expect(link.bytesPerSecond == 50_000_000)
  }

  @Test("a frame that waited behind others, or a small one, teaches nothing about the rate")
  func unmeasurable() {
    var link = LinkEstimate()
    let trip = Self.base + 6 * Self.millisecond
    link.add(
      Self.frame(300_000, delay: 10 * Self.millisecond, trip: trip, ahead: 50_000),
      base: Self.base,
      jitter: 0,
      at: 1_000
    )
    link.add(Self.frame(2_000, delay: 10 * Self.millisecond, trip: trip), base: Self.base, jitter: 0, at: 2_000)
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("a frame the link took within 20 ms found room; one that waited longer found its queue full")
  func blockedAfter() {
    #expect(!LinkEstimate.isBlocked(waited: 19 * Self.millisecond))
    #expect(LinkEstimate.isBlocked(waited: 20 * Self.millisecond))
  }

  @Test("a frame the link took only after a wait cuts the rate at once, and again only after a round trip")
  func blockedCuts() {
    var link = LinkEstimate()
    link.add(
      Self.frame(300_000, delay: 10 * Self.millisecond, gap: 100 * Self.millisecond),
      base: nil,
      jitter: 0,
      at: 1_000
    )
    let learned = link.bytesPerSecond
    link.blocked(at: 200 * Self.millisecond)
    let cut = link.bytesPerSecond
    #expect(cut == learned * 3 / 4)
    link.blocked(at: 250 * Self.millisecond)
    #expect(link.bytesPerSecond == cut)
    link.blocked(at: 300 * Self.millisecond)
    #expect(link.bytesPerSecond < cut)
  }

  @Test("a wait cuts by a quarter only, even when little was delivered while the link stalled")
  func blockedNotToStall() {
    var link = LinkEstimate()
    let ms = Self.millisecond
    link.add(Self.frame(300_000, delay: 10 * ms, gap: 100 * ms), base: nil, jitter: 0, at: 1_000)
    let learned = link.bytesPerSecond
    // Four frames left 10 ms apart and were acknowledged 100 ms apart: what was delivered is far below what left.
    for step: UInt64 in 0..<4 {
      link.add(
        Self.frame(1_000, delay: 10 * ms, trip: (step * 90 + 400) * ms),
        base: nil,
        jitter: 0,
        at: (step * 100 + 500) * ms
      )
    }
    link.blocked(at: 900 * ms)
    #expect(link.bytesPerSecond == learned * 3 / 4)
  }

  @Test("frames waiting in a queue, four in a row, cut the rate once a round trip, never below the floor")
  func queueCuts() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...6 {
      link.add(
        Self.frame(1_000, delay: 80 * Self.millisecond, ahead: 500),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(link.bytesPerSecond < LinkEstimate.starting)
    var floor = LinkEstimate()
    floor.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...9 {
      floor.add(
        Self.frame(1_000, delay: 80 * Self.millisecond, ahead: 500),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(floor.bytesPerSecond == LinkEstimate.rates.lowerBound)
  }

  @Test("one frame held up by jitter among quick ones cuts nothing")
  func jitter() {
    var link = LinkEstimate()
    for step: UInt64 in 0..<40 {
      let delay = (step % 3 == 0 ? 120 : 10) * Self.millisecond
      link.add(Self.frame(1_000, delay: delay), base: Self.base, jitter: 0, at: step * 50 * Self.millisecond)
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
        jitter: 0,
        at: step * Self.millisecond
      )
    }
    #expect(steady.bytesPerSecond == LinkEstimate.starting)
    var queued = LinkEstimate()
    queued.add(Self.frame(1_000, delay: below), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...6 {
      queued.add(
        Self.frame(1_000, delay: below &+ 70 * Self.millisecond, ahead: 500),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(queued.bytesPerSecond < LinkEstimate.starting)
  }

  @Test("frames late for over a second in a row are a slower path, or a clock that jumped: the rate comes back")
  func newPath() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...30 {
      link.add(
        Self.frame(1_000, delay: 120 * Self.millisecond),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("once frames stop waiting, a cut rate comes back, by a twentieth every tenth of a second")
  func recovers() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...4 {
      link.add(
        Self.frame(1_000, delay: 80 * Self.millisecond, ahead: 500),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(link.bytesPerSecond < LinkEstimate.starting)
    for step: UInt64 in 5...45 {
      link.add(
        Self.frame(1_000, delay: 11 * Self.millisecond),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("the least path delay is forgotten after ten seconds, so later delays are judged against the path as it is now")
  func pathRenewed() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...11 {
      link.add(
        Self.frame(1_000, delay: 30 * Self.millisecond),
        base: Self.base,
        jitter: 0,
        at: step * 1_000 * Self.millisecond
      )
    }
    for step: UInt64 in 1...4 {
      let at = (11_000 + step * 100) * Self.millisecond
      link.add(Self.frame(1_000, delay: 60 * Self.millisecond), base: Self.base, jitter: 0, at: at)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("one squeezed arrival among a few samples doesn't set the rate alone")
  func squeezed() {
    var link = LinkEstimate()
    for step: UInt64 in 0..<4 {
      link.add(
        Self.frame(30_000, delay: 10 * Self.millisecond, gap: 10 * Self.millisecond),
        base: nil,
        jitter: 0,
        at: step
      )
    }
    link.add(
      Self.frame(30_000, delay: 10 * Self.millisecond, gap: Self.millisecond + 500_000),
      base: nil,
      jitter: 0,
      at: 5
    )
    #expect(link.bytesPerSecond == 3_000_000)
  }

  @Test("a long frame, timed at a rate believed too low, never sets the path delay the rest are judged against")
  func longFrameNotQuickest() {
    var link = LinkEstimate()
    // Known: 10 ms. A 300 KB frame at 800 KB/s would take 375 ms, so its path reads far too short, and is ignored.
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    link.add(Self.frame(300_000, delay: 40 * Self.millisecond), base: Self.base, jitter: 0, at: 100 * Self.millisecond)
    for step: UInt64 in 2...6 {
      link.add(
        Self.frame(1_000, delay: 12 * Self.millisecond),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(link.bytesPerSecond >= LinkEstimate.starting)
  }

  @Test("a frame too quick to time raises the rate at most eight times over, so one lucky frame can't swing it")
  func quickRaisesBounded() {
    var link = LinkEstimate()
    let trip = Self.base + 500_000
    link.add(Self.frame(300_000, delay: 10 * Self.millisecond, trip: trip), base: Self.base, jitter: 0, at: 1_000)
    #expect(link.bytesPerSecond == 8 * LinkEstimate.starting)
  }

  @Test("a small frame that crossed quickly raises the rate, and one slowed by jitter never lowers it")
  func smallFrames() {
    var link = LinkEstimate()
    link.add(
      Self.frame(3_000, delay: 10 * Self.millisecond, trip: Self.base + 120 * Self.millisecond),
      base: Self.base,
      jitter: 0,
      at: 1
    )
    #expect(link.bytesPerSecond == LinkEstimate.starting)
    link.add(
      Self.frame(3_000, delay: 10 * Self.millisecond, trip: Self.base + 200_000),
      base: Self.base,
      jitter: 0,
      at: 2
    )
    #expect(link.bytesPerSecond > LinkEstimate.starting)
  }

  @Test("lateness within the path's own swing, as on Wi-Fi, is never taken for a queue")
  func jitterIsNotQueue() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 150 * Self.millisecond, at: 0)
    for step: UInt64 in 1...8 {
      let at = step * 100 * Self.millisecond
      link.add(
        Self.frame(1_000, delay: 110 * Self.millisecond),
        base: Self.base,
        jitter: 150 * Self.millisecond,
        at: at
      )
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("a late frame that left alone, as on an idle link in a Wi-Fi spike, cuts nothing")
  func lateAloneCutsNothing() {
    var link = LinkEstimate()
    link.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...8 {
      link.add(
        Self.frame(1_000, delay: 200 * Self.millisecond),
        base: Self.base,
        jitter: 0,
        at: step * 100 * Self.millisecond
      )
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test(
    "a queue cuts the rate straight to what the viewer receives when the link is behind; when it keeps up, a quarter"
  )
  func cutToDelivered() {
    // Frames of 40 KB leaving every 50 ms and arriving every 100 ms: 400 KB/s getting through, half what is sent.
    var behind = LinkEstimate()
    behind.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...4 {
      let at = step * 100 * Self.millisecond
      let frame = Self.frame(40_000, delay: 200 * Self.millisecond, trip: step * 50 * Self.millisecond, ahead: 40_000)
      behind.add(frame, base: Self.base, jitter: 0, at: at)
    }
    #expect(behind.bytesPerSecond <= 400_000)
    // The same frames arriving as fast as they left: the link keeps up, and the cut is a quarter.
    var keepsUp = LinkEstimate()
    keepsUp.add(Self.frame(1_000, delay: 10 * Self.millisecond), base: Self.base, jitter: 0, at: 0)
    for step: UInt64 in 1...4 {
      let at = step * 100 * Self.millisecond
      keepsUp.add(Self.frame(40_000, delay: 200 * Self.millisecond, ahead: 40_000), base: Self.base, jitter: 0, at: at)
    }
    #expect(keepsUp.bytesPerSecond > 400_000)
  }

}
