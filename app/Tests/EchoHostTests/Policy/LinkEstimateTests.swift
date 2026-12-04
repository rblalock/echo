import Testing

@testable import EchoHost

struct LinkEstimateTests {
  private static let millisecond: UInt64 = 1_000_000
  // The path's own one-way delay, as the probes find it.
  private static let path = 10 * millisecond

  private static func frame(_ bytes: Int, delay: UInt64, trip: UInt64 = 0, ahead: Int = 0) -> Delivery {
    Delivery(bytes: bytes, ahead: ahead, trip: trip, delay: delay)
  }

  // Frames of 30 KB leaving every 10 ms from `from` until `until` and arriving on the path's own delay: 3 MB/s.
  private static func steady(_ link: inout LinkEstimate, from: UInt64, until: UInt64) {
    for sent in stride(from: from, to: until, by: Int(10 * millisecond)) {
      link.add(frame(30_000, delay: path, trip: 2 * path, ahead: 30_000), at: sent + 2 * path)
    }
  }

  @Test("before anything is timed the link is assumed slow; then it is what the viewer received over at least 150 ms")
  func learns() {
    var link = LinkEstimate()
    #expect(link.bytesPerSecond == LinkEstimate.starting)
    #expect(link.delivered == nil)
    Self.steady(&link, from: 0, until: 160 * Self.millisecond)
    #expect(link.delivered == 3_000_000)
  }

  @Test("frames a radio held and let go together are timed over the time they took to leave, not by their trip")
  func radioHolds() {
    // 20 KB every 16 ms, 1.25 MB/s, through a radio that lets traffic go every 100 ms: each frame's trip is mostly the
    // wait, so timed alone it would say 200 KB/s.
    var link = LinkEstimate()
    for index: UInt64 in 0..<40 {
      let sent = index * 16 * Self.millisecond
      let release = (sent / (100 * Self.millisecond) + 1) * 100 * Self.millisecond
      let delay = release - sent
      let back = 5 * Self.millisecond
      link.add(Self.frame(20_000, delay: delay, trip: delay + back), at: release + back)
    }
    let sent = 1_100_000...1_300_000
    #expect(link.delivered.map { sent.contains($0) } == true)
  }

  @Test("side bytes that left between two frames count in what the link delivered")
  func sideBytes() {
    // 15 KB frames every 10 ms, and as many side bytes beside each: 3 MB/s delivered, not the frames' 1.5 MB/s.
    var link = LinkEstimate()
    for sent in stride(from: 0, to: 160 * Self.millisecond, by: Int(10 * Self.millisecond)) {
      link.sideSent(15_000, at: sent + 5 * Self.millisecond)
      link.add(Self.frame(15_000, delay: Self.path, trip: 2 * Self.path, ahead: 15_000), at: sent + 2 * Self.path)
    }
    #expect(link.delivered == 3_000_000)
  }

  @Test("a span sent at under half the rate says only that the link carries that much: it never lowers what is known")
  func idleNeverLowers() {
    var link = LinkEstimate()
    #expect(link.bytesPerSecond == LinkEstimate.starting)
    for step: UInt64 in 0..<40 {
      link.add(Self.frame(1_000, delay: Self.path), at: step * 100 * Self.millisecond)
    }
    #expect(link.delivered == nil)
    Self.steady(&link, from: 4_000 * Self.millisecond, until: 4_160 * Self.millisecond)
    for step: UInt64 in 0..<30 {
      link.add(Self.frame(1_000, delay: Self.path), at: (4_200 + step * 100) * Self.millisecond)
    }
    #expect(link.delivered == 3_000_000)
  }

  @Test(
    "while frames wait for nothing, what is sent probes for more: by half while that grows, a quarter once it doesn't"
  )
  func probes() {
    var link = LinkEstimate()
    Self.steady(&link, from: 0, until: 160 * Self.millisecond)
    #expect(link.bytesPerSecond == 4_500_000)
    // Two spans later the probe ends, having found nothing more: what is sent is what is delivered.
    Self.steady(&link, from: 160 * Self.millisecond, until: 500 * Self.millisecond)
    #expect(link.bytesPerSecond == 3_000_000)
    // Two seconds after that, the next probe, a quarter above.
    Self.steady(&link, from: 500 * Self.millisecond, until: 2_500 * Self.millisecond)
    #expect(link.bytesPerSecond == 3_750_000)
  }

  @Test("what the link carries is what it delivered, neither probing nor draining; a cut ends a probe and goes below")
  func carried() {
    var link = LinkEstimate()
    #expect(link.carried == LinkEstimate.starting)
    Self.steady(&link, from: 0, until: 160 * Self.millisecond)
    #expect(link.bytesPerSecond == 4_500_000)
    #expect(link.carried == 3_000_000)
    link.blocked(at: 200 * Self.millisecond)
    #expect(link.carried == 2_250_000)
    #expect(link.bytesPerSecond == 2_250_000)
  }

  @Test("frames that wait beyond the path's least, from the probes, send a tenth below what is delivered, so it drains")
  func drains() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    Self.steady(&link, from: 0, until: 500 * Self.millisecond)
    #expect(link.hasRoom)
    for step: UInt64 in 0..<4 {
      let at = (520 + step * 10) * Self.millisecond
      link.add(Self.frame(30_000, delay: 4 * Self.path, ahead: 30_000), at: at)
    }
    #expect(!link.hasRoom)
    #expect(link.bytesPerSecond == 2_700_000)
  }

  @Test("frames over 40 ms late for 50 ms in a row behind others cut the rate once a round trip, never below the floor")
  func queueCuts() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 1...4 {
      link.add(Self.frame(1_000, delay: 8 * Self.path, ahead: 500), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting * 3 / 4)
    #expect(link.cuts == 1)
    for step: UInt64 in 5...12 {
      link.add(Self.frame(1_000, delay: 8 * Self.path, ahead: 500), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.rates.lowerBound)
  }

  @Test("frames a radio held and let go come late all at once, then on time, and cut nothing")
  func clumpCutsNothing() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 0..<6 {
      let late = Self.frame(1_000, delay: (30 - step * 2) * Self.path, ahead: 5_000)
      link.add(late, at: 300 * Self.millisecond + step * 100_000)
    }
    for step: UInt64 in 0..<6 {
      let onTime = Self.frame(1_000, delay: Self.path, ahead: 5_000)
      link.add(onTime, at: (310 + step * 16) * Self.millisecond)
    }
    #expect(link.cuts == 0)
  }

  // Probes whose one-way delays swing by `by` over the path's own, as a radio holding traffic makes them: one in five
  // crosses on the path's least.
  private static func swinging(_ link: inout LinkEstimate, by: UInt64) {
    for index: UInt64 in 0..<20 {
      link.probed(oneWay: path + (index % 5 == 0 ? 0 : by), at: index * 250 * millisecond)
    }
  }

  @Test("lateness within the path's swing, the least over a hold, is never taken for a queue")
  func holdIsNotQueue() {
    var link = LinkEstimate()
    Self.swinging(&link, by: 120 * Self.millisecond)
    // Frames every 16 ms; a radio holds them for up to 100 ms, so only one in six crosses on the path's own delay.
    for index: UInt64 in 0..<120 {
      let sent = 5_000 * Self.millisecond + index * 16 * Self.millisecond
      let delay = index % 6 == 5 ? Self.path : (10 - index % 6) * Self.path
      link.add(Self.frame(1_000, delay: delay, ahead: 5_000), at: sent + delay)
    }
    #expect(link.cuts == 0)
  }

  @Test("the swing a queue is judged over is the probes' one way: within it a hold leaves room, beyond it frames wait")
  func swingFromProbes() {
    // Frames on time every 16 ms, then four held 60 ms, as a radio holds what crosses it.
    func hasRoom(swing: UInt64) -> Bool {
      var link = LinkEstimate()
      Self.swinging(&link, by: swing)
      for index: UInt64 in 0..<16 {
        let sent = 5_000 * Self.millisecond + index * 16 * Self.millisecond
        let delay = index < 12 ? Self.path : Self.path + 60 * Self.millisecond
        link.add(Self.frame(1_000, delay: delay, trip: delay, ahead: 5_000), at: sent + delay)
      }
      return link.hasRoom
    }
    #expect(hasRoom(swing: 100 * Self.millisecond))
    #expect(!hasRoom(swing: 0))
  }

  @Test("one frame held up by jitter among quick ones cuts nothing")
  func jitter() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 0..<40 {
      let delay = (step % 3 == 0 ? 12 : 1) * Self.path
      link.add(Self.frame(1_000, delay: delay, ahead: 500), at: step * 50 * Self.millisecond)
    }
    #expect(link.cuts == 0)
  }

  @Test("delays that wrap around zero across the two clocks are judged by their difference")
  func wrapped() {
    let below = UInt64.max - 20 * Self.millisecond
    var steady = LinkEstimate()
    steady.probed(oneWay: below, at: 0)
    for step: UInt64 in 0..<20 {
      steady.add(Self.frame(1_000, delay: below &+ step % 2 * Self.millisecond, ahead: 500), at: step)
    }
    #expect(steady.cuts == 0)
    var queued = LinkEstimate()
    queued.probed(oneWay: below, at: 0)
    for step: UInt64 in 1...6 {
      let late = Self.frame(1_000, delay: below &+ 70 * Self.millisecond, ahead: 500)
      queued.add(late, at: step * 100 * Self.millisecond)
    }
    #expect(queued.cuts > 0)
  }

  @Test("frames late for over a second are a slower path once one that left alone is late too: the rate comes back")
  func newPath() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 1...15 {
      link.add(Self.frame(1_000, delay: 12 * Self.path, ahead: 500), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond < LinkEstimate.starting)
    link.add(Self.frame(1_000, delay: 12 * Self.path), at: 1_600 * Self.millisecond)
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("frames late for over a second that all left behind others are a queue that stands, never a slower path")
  func standingQueue() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 1...30 {
      link.add(Self.frame(1_000, delay: 12 * Self.path, ahead: 500), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.rates.lowerBound)
  }

  @Test("once frames stop waiting, a cut rate comes back, by a twentieth every tenth of a second")
  func recovers() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 1...4 {
      link.add(Self.frame(1_000, delay: 8 * Self.path, ahead: 500), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting * 3 / 4)
    for step: UInt64 in 5...7 {
      link.add(Self.frame(1_000, delay: Self.path), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond < LinkEstimate.starting)
    for step: UInt64 in 8...10 {
      link.add(Self.frame(1_000, delay: Self.path), at: step * 100 * Self.millisecond)
    }
    #expect(link.bytesPerSecond == LinkEstimate.starting)
  }

  @Test("the path's least is the probes': without it large frames can't be judged, with it their queue cuts")
  func probesGiveThePath() {
    // 30 KB frames at 800 KB/s take 37 ms on the wire: too long to be sure of their own path.
    var unknown = LinkEstimate()
    var known = LinkEstimate()
    known.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 1...6 {
      let late = Self.frame(30_000, delay: 15 * Self.path, ahead: 30_000)
      unknown.add(late, at: step * 100 * Self.millisecond)
      known.add(late, at: step * 100 * Self.millisecond)
    }
    #expect(unknown.cuts == 0)
    #expect(known.cuts > 0)
  }

  @Test("a probe starts only on a frame that came on time: one late may be the first of a queue the rest don't show")
  func probeWaitsForOnTime() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    // The first probe ends at 470 ms having found nothing more, so the next is due at 2.47 s.
    Self.steady(&link, from: 0, until: 2_400 * Self.millisecond)
    #expect(link.bytesPerSecond == 3_000_000)
    let late = Self.frame(30_000, delay: 11 * Self.path, trip: 12 * Self.path, ahead: 30_000)
    link.add(late, at: 2_570 * Self.millisecond)
    #expect(link.bytesPerSecond == 3_000_000)
    Self.steady(&link, from: 2_560 * Self.millisecond, until: 2_570 * Self.millisecond)
    #expect(link.bytesPerSecond == 3_750_000)
  }

  @Test("the least probe is forgotten after ten seconds, and the least since takes its place, not the latest")
  func pathRenewed() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    link.probed(oneWay: 3 * Self.path, at: 1_000 * Self.millisecond)
    link.probed(oneWay: 5 * Self.path, at: 10_500 * Self.millisecond)
    // 75 ms late against the 30 ms probe is a queue; against the 50 ms one it wouldn't be.
    for step: UInt64 in 1...6 {
      let late = Self.frame(1_000, delay: 75 * Self.millisecond, ahead: 500)
      link.add(late, at: (10_500 + step * 100) * Self.millisecond)
    }
    #expect(link.cuts > 0)
  }

  @Test("a frame sure of its path renews the least as a probe does: with the least since, not its own")
  func frameRenewsPath() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    link.probed(oneWay: 3 * Self.path, at: 1_000 * Self.millisecond)
    // Ten seconds on, a small frame a radio held 60 ms: the least since, 30 ms, takes the place of the 10 ms, not it.
    link.add(Self.frame(1_000, delay: 6 * Self.path), at: 10_500 * Self.millisecond)
    for step: UInt64 in 1...6 {
      let late = Self.frame(1_000, delay: 75 * Self.millisecond, ahead: 500)
      link.add(late, at: (10_500 + step * 100) * Self.millisecond)
    }
    #expect(link.cuts > 0)
  }

  @Test("a long frame, timed at a rate believed too low, never sets the path delay the rest are judged against")
  func longFrameNotQuickest() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    // A 300 KB frame at 800 KB/s would take 375 ms, so its path reads far too short, and is ignored.
    link.add(Self.frame(300_000, delay: 4 * Self.path), at: 100 * Self.millisecond)
    for step: UInt64 in 2...6 {
      link.add(Self.frame(1_000, delay: 12 * Self.millisecond, ahead: 500), at: step * 100 * Self.millisecond)
    }
    #expect(link.cuts == 0)
  }

  @Test("a late frame that left alone, as on an idle link in a Wi-Fi spike, cuts nothing")
  func lateAloneCutsNothing() {
    var link = LinkEstimate()
    link.probed(oneWay: Self.path, at: 0)
    for step: UInt64 in 1...8 {
      link.add(Self.frame(1_000, delay: 20 * Self.path), at: step * 100 * Self.millisecond)
    }
    #expect(link.cuts == 0)
  }

  @Test(
    "a queue cuts the rate straight to what the viewer receives when the link is behind; when it keeps up, a quarter"
  )
  func cutToArriving() {
    // Both learn 3 MB/s, which they remember two seconds. Then frames of 40 KB leave every 50 ms and arrive every
    // 100 ms, later and later: 400 KB/s getting through, half what is sent.
    var behind = LinkEstimate()
    behind.probed(oneWay: Self.path, at: 0)
    Self.steady(&behind, from: 0, until: 500 * Self.millisecond)
    for step: UInt64 in 1...6 {
      let sent = (500 + step * 50) * Self.millisecond
      let delay = (250 + step * 50) * Self.millisecond
      let back = 10 * Self.millisecond
      let frame = Self.frame(40_000, delay: delay, trip: delay + back, ahead: 40_000)
      behind.add(frame, at: sent + delay + back)
    }
    #expect(behind.bytesPerSecond <= 400_000)
    // The same frames late by as much but arriving as fast as they left: the link keeps up, and the cut is a quarter.
    var keepsUp = LinkEstimate()
    keepsUp.probed(oneWay: Self.path, at: 0)
    Self.steady(&keepsUp, from: 0, until: 500 * Self.millisecond)
    for step: UInt64 in 1...6 {
      let sent = (500 + step * 100) * Self.millisecond
      let delay = 300 * Self.millisecond
      let back = 10 * Self.millisecond
      let frame = Self.frame(40_000, delay: delay, trip: delay + back, ahead: 40_000)
      keepsUp.add(frame, at: sent + delay + back)
    }
    #expect(keepsUp.bytesPerSecond > 1_000_000)
  }

  @Test("a frame the link took within 20 ms found room; one that waited longer found its queue full")
  func blockedAfter() {
    #expect(!LinkEstimate.isBlocked(waited: 19 * Self.millisecond))
    #expect(LinkEstimate.isBlocked(waited: 20 * Self.millisecond))
  }

  @Test("a frame the link took only after a wait cuts the rate at once, and again only after a round trip")
  func blockedCuts() {
    var link = LinkEstimate()
    link.blocked(at: 200 * Self.millisecond)
    let cut = link.bytesPerSecond
    #expect(cut == LinkEstimate.starting * 3 / 4)
    link.blocked(at: 250 * Self.millisecond)
    #expect(link.bytesPerSecond == cut)
    link.blocked(at: 300 * Self.millisecond)
    #expect(link.bytesPerSecond < cut)
  }

  @Test("a wait cuts by a quarter only, even when little was delivered while the link stalled")
  func blockedNotToStall() {
    var link = LinkEstimate()
    // Four frames left 10 ms apart and were acknowledged 100 ms apart: what arrived is far below what left.
    for step: UInt64 in 0..<4 {
      let frame = Self.frame(1_000, delay: Self.path, trip: (step * 90 + 400) * Self.millisecond)
      link.add(frame, at: (step * 100 + 500) * Self.millisecond)
    }
    let before = link.bytesPerSecond
    link.blocked(at: 900 * Self.millisecond)
    #expect(link.bytesPerSecond == before * 3 / 4)
  }
}
