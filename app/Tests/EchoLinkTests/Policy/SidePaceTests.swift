import EchoWire
import Foundation
import Testing

@testable import EchoLink

struct SidePaceTests {
  private static let millisecond: UInt64 = 1_000_000
  private static let second: UInt64 = 1_000_000_000

  // Probes every 50 ms, as the viewer sends them, each with the round trip `trip` gives, while side bytes go at the
  // rate when `sending`; the rate after each probe.
  @discardableResult
  private static func drive(
    _ pace: inout SidePace,
    from: UInt64 = 0,
    for duration: UInt64,
    sending: Bool = true,
    trip: (UInt64) -> UInt64
  ) -> [Int] {
    var rates: [Int] = []
    for at in stride(from: from, to: from + duration, by: Int(50 * millisecond)) {
      if sending {
        pace.sent(pace.bytesPerSecond / 20)
      }
      pace.heard(trip(at), at: at)
      rates.append(pace.bytesPerSecond)
    }
    return rates
  }

  // A steady 20 ms round trip for three seconds, then `trip`: how the first cut changed the rate.
  private static func firstCut(at trip: UInt64) -> Double? {
    var pace = SidePace()
    drive(&pace, for: 3 * second) { _ in 20 * millisecond }
    #expect(pace.target == 10 * millisecond)
    for at in stride(from: 3 * second, to: 4 * second, by: Int(50 * millisecond)) {
      let before = pace.bytesPerSecond
      pace.sent(before / 20)
      pace.heard(trip, at: at)
      if pace.cuts > 0 {
        return Double(pace.bytesPerSecond) / Double(before)
      }
    }
    return nil
  }

  @Test("a piece is 5 ms of the rate, at least a packet and at most a data message")
  func piece() {
    var pace = SidePace()
    #expect(pace.piece == SidePace.starting / 200)
    Self.drive(&pace, for: 6 * Self.second) { _ in 2 * Self.millisecond }
    #expect(pace.bytesPerSecond > 20_000_000)
    #expect(pace.piece == 64 * 1024)
    Self.drive(&pace, from: 6 * Self.second, for: 30 * Self.second) { at in
      (2 + (at / Self.millisecond - 6_000) / 10) * Self.millisecond
    }
    #expect(pace.bytesPerSecond == SidePace.rates.lowerBound)
    #expect(pace.piece == SidePace.leastPiece)
    #expect(pace.gap(after: pace.piece) == UInt64(pace.piece) * 1_000_000_000 / 64_000)
  }

  @Test("a queue past the target cuts the rate by a share that grows with it, at most by half a step")
  func cuts() throws {
    // A path that holds steady gets the least target, 10 ms: 40 ms over it is three targets' worth, a 15% cut.
    let small = try #require(Self.firstCut(at: 60 * Self.millisecond))
    let large = try #require(Self.firstCut(at: 520 * Self.millisecond))
    #expect(abs(small - 0.85) < 0.01)
    #expect(abs(large - 0.5) < 0.01)
  }

  @Test("the rate rises only while side bytes kept up with it and the queue stays under its target")
  func rises() {
    var idle = SidePace()
    Self.drive(&idle, for: 5 * Self.second, sending: false) { _ in 20 * Self.millisecond }
    #expect(idle.bytesPerSecond == SidePace.starting)
    // A stream waiting on the disk sends a fifth of its rate.
    var slow = SidePace()
    for at in stride(from: 0, to: 5 * Self.second, by: Int(50 * Self.millisecond)) {
      slow.sent(slow.bytesPerSecond / 100)
      slow.heard(20 * Self.millisecond, at: at)
    }
    #expect(slow.bytesPerSecond == SidePace.starting)
    var near = SidePace()
    Self.drive(&near, for: 5 * Self.second) { at in
      (20 + at / (50 * Self.millisecond) % 5 * 5) * Self.millisecond
    }
    #expect(near.bytesPerSecond > SidePace.starting)
    #expect(near.cuts == 0)
  }

  @Test("between transfers the rate stays where the last one left it, even behind the queue it left")
  func betweenTransfers() {
    var pace = SidePace()
    Self.drive(&pace, for: 3 * Self.second + 50 * Self.millisecond) { _ in 20 * Self.millisecond }
    let left = (rate: pace.bytesPerSecond, cuts: pace.cuts)
    Self.drive(&pace, from: 3 * Self.second + 50 * Self.millisecond, for: 5 * Self.second, sending: false) { _ in
      320 * Self.millisecond
    }
    #expect(pace.bytesPerSecond == left.rate)
    #expect(pace.cuts == left.cuts)
  }

  @Test("a transfer that starts behind a queue is cut from its rate, not from the little it sent so far")
  func startsBehindQueue() {
    var pace = SidePace()
    Self.drive(&pace, for: 3 * Self.second + 50 * Self.millisecond) { _ in 20 * Self.millisecond }
    Self.drive(&pace, from: 3 * Self.second + 50 * Self.millisecond, for: 2 * Self.second, sending: false) { at in
      (at < 4_800 * Self.millisecond ? 20 : 80) * Self.millisecond
    }
    let left = pace.bytesPerSecond
    pace.sent(left / 200)
    pace.heard(80 * Self.millisecond, at: 5_050 * Self.millisecond)
    pace.heard(80 * Self.millisecond, at: 5_100 * Self.millisecond)
    #expect(pace.cuts == 1)
    #expect(pace.bytesPerSecond >= left / 2)
  }

  @Test("a stream held back by its credit is cut from what it carried, not from the rate it was paced at")
  func heldBack() {
    var pace = SidePace()
    Self.drive(&pace, for: 3 * Self.second) { _ in 2 * Self.millisecond }
    #expect(pace.bytesPerSecond > 10_000_000)
    // Credit comes back at 500 KB/s, behind a queue of 200 ms.
    for at in stride(from: 3 * Self.second, to: 4 * Self.second, by: Int(50 * Self.millisecond)) {
      pace.sent(25_000)
      pace.heard(202 * Self.millisecond, at: at)
    }
    #expect(pace.bytesPerSecond <= 500_000)
  }

  @Test("after eight seconds of sending the rate drops to its floor for a moment, then comes back where it was")
  func dips() throws {
    var pace = SidePace()
    let rates = Self.drive(&pace, for: 10 * Self.second) { _ in 2 * Self.millisecond }
    let dip = try #require(rates.firstIndex(of: SidePace.rates.lowerBound))
    let back = try #require(rates[dip...].firstIndex { $0 > SidePace.rates.lowerBound })
    #expect(dip * 50 >= 8_000)
    #expect((back - dip) * 50 <= 400)
    #expect(rates[back] == rates[dip - 1])
    var dipping = SidePace()
    Self.drive(&dipping, for: UInt64(dip + 1) * 50 * Self.millisecond) { _ in 2 * Self.millisecond }
    #expect(dipping.bytesPerSecond == SidePace.rates.lowerBound)
    // A 64 KiB piece sized before the dip waits no longer than the dip.
    #expect(dipping.gap(after: 64 * 1024) == 300 * Self.millisecond)
  }

  @Test("a probe stamped before the one already heard is taken without stopping the pace")
  func earlier() {
    var pace = SidePace()
    Self.drive(&pace, from: 2 * Self.second, for: 500 * Self.millisecond) { _ in 20 * Self.millisecond }
    pace.heard(20 * Self.millisecond, at: Self.second)
    #expect(pace.bytesPerSecond >= SidePace.starting)
  }

  @Test("a lucky probe sets no base: where the round trip sits at 50–70 ms, one at 20 ms doesn't hold the rate down")
  func luckyProbe() {
    var pace = SidePace()
    let swing = { (at: UInt64) in (50 + at / (50 * Self.millisecond) % 5 * 5) * Self.millisecond }
    Self.drive(&pace, for: 5 * Self.second, sending: false) { at in
      at == 2 * Self.second ? 20 * Self.millisecond : swing(at)
    }
    Self.drive(&pace, from: 5 * Self.second, for: 5 * Self.second, trip: swing)
    #expect(pace.cuts == 0)
    #expect(pace.bytesPerSecond >= 4 * SidePace.starting)
  }

  @Test("a queue that stays past the target dips at once, and the base the dip reads follows the path's own rise")
  func risenPath() throws {
    var pace = SidePace()
    Self.drive(&pace, for: 3 * Self.second) { _ in 20 * Self.millisecond }
    let before = pace.bytesPerSecond
    let rates = Self.drive(&pace, from: 3 * Self.second, for: 4 * Self.second) { _ in 60 * Self.millisecond }
    let dip = try #require(rates.firstIndex(of: SidePace.rates.lowerBound))
    #expect(dip * 50 <= 1_000)
    #expect(pace.queue == 0)
    #expect(pace.bytesPerSecond >= before)
  }

  @Test("a path whose own round trip rises 100 ms, past the ceiling, is followed: the dip's reading is the base")
  func risenFar() {
    var pace = SidePace()
    Self.drive(&pace, for: 3 * Self.second) { _ in 20 * Self.millisecond }
    let before = pace.bytesPerSecond
    Self.drive(&pace, from: 3 * Self.second, for: 3 * Self.second) { _ in 120 * Self.millisecond }
    #expect(pace.base == 120 * Self.millisecond)
    #expect(pace.queue == 0)
    #expect(pace.bytesPerSecond >= before)
  }

  @Test("what may sit unread is 250 ms of the rate, within the window, and never so little credit can't come back")
  func unread() {
    var pace = SidePace()
    #expect(pace.unread == SideCredit.topUp + Framing.headerSize + FileData.longest)
    Self.drive(&pace, for: 6 * Self.second) { _ in 2 * Self.millisecond }
    #expect(pace.unread == FileCredit.window)
  }

  @Test("on a wired network with room the rate reaches tens of MB/s within two seconds")
  func wired() {
    var pace = SidePace()
    Self.drive(&pace, for: 2 * Self.second) { at in
      Self.millisecond + at / (50 * Self.millisecond) % 3 * 100_000
    }
    #expect(pace.bytesPerSecond >= 10_000_000)
  }

  @Test(
    "on a 2.4 GHz Wi-Fi beside a picture, files take most of the room left while the round trip's median rises 50 ms",
    arguments: 0..<8
  )
  func wifi(seed: UInt64) {
    let link = SideLink.wifi(seed: seed)
    let quiet = link.run(sending: false)
    let loaded = link.run(sending: true)
    // 740–800 KB/s of the 900 KB/s left beside the picture, the median 29–49 ms higher; 609–743 KB/s and 6–16 ms with
    // the base the least of ten seconds' probes.
    #expect(loaded.median <= quiet.median + 50 * Self.millisecond)
    #expect(loaded.p95 <= quiet.p95 + 80 * Self.millisecond)
    #expect(loaded.rate >= 700_000)
    let took = loaded.seconds(toCarry: 6_300_000)
    #expect(took.map { $0 <= 10 } == true)
  }

  @Test("on a faster Wi-Fi that swings alike, files go at MB/s and the round trip's median barely moves")
  func fasterWifi() {
    for seed in UInt64(0)..<4 {
      let link = SideLink.wifi(6_000_000, seed: seed)
      let quiet = link.run(sending: false)
      let loaded = link.run(sending: true)
      // 1.4–1.7 MB/s: the credit window, 256 KiB, comes back a round trip of this Wi-Fi's own later.
      #expect(loaded.median <= quiet.median + 15 * Self.millisecond)
      #expect(loaded.rate >= 1_400_000)
    }
  }

  @Test(
    "on a path over the internet whose least round trip wanders, files take most of the link beside a still picture",
    arguments: 0..<8
  )
  func internet(seed: UInt64) {
    let link = SideLink.internet(seed: seed)
    let quiet = link.run(sending: false)
    let loaded = link.run(sending: true)
    // 680–830 KB/s of the 970 KB/s the picture leaves, the median 15–39 ms higher; 73–198 KB/s with the base the least
    // of ten seconds' probes, cut 149–191 times in 30 s, as the real path's 214 KB/s was cut 287 times in 166 s.
    #expect(loaded.median <= quiet.median + 50 * Self.millisecond)
    #expect(loaded.rate >= 650_000)
  }

  @Test("on that path beside a 300 KB/s picture, files take most of what the picture leaves")
  func internetPicture() {
    for seed in UInt64(0)..<4 {
      var link = SideLink.internet(seed: seed)
      link.picture = 300_000
      let quiet = link.run(sending: false)
      let loaded = link.run(sending: true)
      // 570–620 KB/s of the 700 KB/s left; 76–251 KB/s before.
      #expect(loaded.median <= quiet.median + 50 * Self.millisecond)
      #expect(loaded.rate >= 500_000)
    }
  }

  @Test("on that path a file dropped as the viewer opens goes as fast as one dropped later")
  func internetAtOnce() {
    for seed in UInt64(0)..<4 {
      var link = SideLink.internet(seed: seed)
      link.idleFirst = 0
      let quiet = link.run(sending: false)
      let loaded = link.run(sending: true)
      // Nothing read while idle: the base is the least of the probes until the first dip reads it.
      #expect(loaded.median <= quiet.median + 50 * Self.millisecond)
      #expect(loaded.rate >= 650_000)
    }
  }

  @Test("on a Wi-Fi swinging more, carrying 1.3 MB/s beside a still picture, files go near 1 MB/s")
  func swingingPath() {
    for seed in UInt64(0)..<8 {
      var link = SideLink.wifi(1_300_000, seed: seed)
      link.jitter = 50
      link.picture = 30_000
      let quiet = link.run(sending: false)
      let loaded = link.run(sending: true)
      // 870–990 KB/s, the median 6–27 ms higher; 126–315 KB/s before. The credit window holds it there: 384 KiB gave
      // 920–1,090 KB/s, a fallen link's queue twice as long, and the 1.2 MB/s Wi-Fi's median 10–20 ms higher.
      #expect(loaded.median <= quiet.median + 50 * Self.millisecond)
      #expect(loaded.rate >= 850_000)
    }
  }

  @Test("on a clean wired network files go at tens of MB/s and the round trip barely moves")
  func cleanWired() {
    let link = SideLink.steady(50_000_000, least: 2 * Self.millisecond, jitter: 0.2)
    let quiet = link.run(sending: false)
    let loaded = link.run(sending: true)
    #expect(loaded.median <= quiet.median + 5 * Self.millisecond)
    #expect(loaded.rate >= 40_000_000)
  }

  @Test("on a steady path with room the queue files add stays near the least target")
  func steadyPath() {
    let link = SideLink.steady(3_000_000, least: 20 * Self.millisecond, jitter: 2)
    let quiet = link.run(sending: false)
    let loaded = link.run(sending: true)
    // A fixed 20 ms target held this path's median 30 ms higher.
    #expect(loaded.median <= quiet.median + 10 * Self.millisecond)
    #expect(loaded.rate >= 2_200_000)
  }

  @Test("on a steady path switched to one 100 ms longer, files are back near full rate within four seconds")
  func relayed() {
    var link = SideLink.steady(3_000_000, least: 20 * Self.millisecond, jitter: 2)
    link.rises = (after: 8, by: 100 * Self.millisecond)
    let loaded = link.run(sending: true)
    // Each second from 12 s on carried 1.0–1.6 MB/s, the credit window holding it on the longer path; with the base
    // held at the ceiling, 64–630 KB/s from 9 to 15 s.
    #expect(loaded.carried[12...].allSatisfy { $0 >= 1_000_000 })
  }

  @Test("a Wi-Fi whose rate falls tenfold mid-transfer is followed, and three seconds on its queue is under 70 ms")
  func wifiFalls() {
    for seed in UInt64(0)..<4 {
      var link = SideLink.wifi(6_000_000, seed: seed)
      link.falls = (after: 15, bytesPerSecond: 600_000)
      let quiet = link.run(sending: false, from: 18)
      let loaded = link.run(sending: true, from: 18)
      // 16–62 ms higher, where it was 3–8 ms with the base the least of ten seconds' probes; the first two seconds
      // after the fall 0.3–0.5 s.
      #expect(loaded.median <= quiet.median + 70 * Self.millisecond)
      #expect(loaded.p95 <= quiet.p95 + 80 * Self.millisecond)
      // 230–280 KB/s of the 300 KB/s left beside the picture, against 170–210 KB/s.
      #expect(loaded.rate >= 200_000)
    }
  }
}
