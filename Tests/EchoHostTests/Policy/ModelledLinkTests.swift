import Testing

@testable import EchoHost

/// The whole schedule against modelled links, so every tuning rule together keeps the frame rate, delay and quality a
/// scroll had when they were set.
struct ModelledLinkTests {
  private static let millisecond: UInt64 = 1_000_000
  // A 2400 × 1600 region scrolling: every capture changes all of it.
  private static let scroll = 2400 * 1600
  // A smaller region, whose frames at the coarsest QP cost about what a Mac on 2.4 GHz Wi-Fi sent while scrolling.
  private static let smallScroll = 1600 * 1000

  @Test("on a fast local network a scroll goes at 60 frames a second, sharp, and a still picture is sharp in 0.35 s")
  func localNetwork() {
    let run = ModelledLink(bytesPerSecond: 50_000_000, oneWay: Self.millisecond)
      .scroll(changed: Self.scroll, seconds: 6)
    #expect(run.framesPerSecond >= 55)
    #expect(run.qp <= 22)
    #expect(run.delay < 40)
    #expect(run.sharpAfter.map { $0 <= 350 } == true)
  }

  @Test("over Tailscale at 3 MB/s a scroll keeps over 40 frames a second with under 80 ms of delay")
  func tailscale() {
    let run = ModelledLink(bytesPerSecond: 3_000_000, oneWay: 10 * Self.millisecond)
      .scroll(changed: Self.scroll, seconds: 10)
    #expect(run.framesPerSecond >= 40)
    #expect(run.delay < 80)
  }

  @Test("on a long path the rate never collapses: a 70 ms round trip still moves at over 40 frames a second")
  func longPath() {
    let run = ModelledLink(bytesPerSecond: 3_000_000, oneWay: 35 * Self.millisecond)
      .scroll(changed: Self.scroll, seconds: 20)
    #expect(run.framesPerSecond >= 40)
    #expect(run.delay < 120)
  }

  @Test("a slow relayed link still moves at over 30 frames a second, coarser")
  func relayed() {
    let run = ModelledLink(bytesPerSecond: 1_500_000, oneWay: 40 * Self.millisecond)
      .scroll(changed: Self.scroll, seconds: 20)
    #expect(run.framesPerSecond >= 30)
    #expect(run.delay < 160)
  }

  @Test(
    "on Wi-Fi that holds traffic 80–110 ms a scroll uses the link's rate, frames out together, and no queue grows"
  )
  func wifi() {
    // Timing frames one at a time held this link at 336 KB/s, 17 frames a second at QP 44, one frame on its way.
    let run = ModelledLink(bytesPerSecond: 4_000_000, oneWay: 2 * Self.millisecond, radio: ModelledLink.Radio())
      .scroll(changed: Self.smallScroll, seconds: 20)
    #expect(run.delivered >= 3_200_000)
    #expect(run.framesPerSecond >= 45)
    #expect(run.qp <= 26)
    #expect(run.ahead >= 3)
    #expect(run.delay < 110)
    #expect(run.lastDelay < 110)
    #expect(run.sharpAfter.map { $0 <= 500 } == true)
  }

  @Test("on a slow Wi-Fi of 300 KB/s the rate stays at what it carries, and no queue builds")
  func slowWifi() {
    // Timing frames one at a time believed this link 494 KB/s, above what it carries.
    let run = ModelledLink(bytesPerSecond: 300_000, oneWay: 2 * Self.millisecond, radio: ModelledLink.Radio())
      .scroll(changed: Self.smallScroll, seconds: 20)
    #expect(run.rate <= 330_000)
    #expect(run.delay < 200)
    #expect(run.lastDelay < 200)
  }

  @Test("on a slow wired link of 300 KB/s frames go one at a time, as quickly as before")
  func slowWired() {
    let run = ModelledLink(bytesPerSecond: 300_000, oneWay: 5 * Self.millisecond)
      .scroll(changed: Self.scroll, seconds: 20)
    #expect(run.rate <= 330_000)
    #expect(run.ahead == 0)
    #expect(run.delay < 130)
  }

  @Test("a Wi-Fi whose rate falls fourfold mid-scroll is followed, and the queue the fall left drains")
  func wifiFalls() {
    var link = ModelledLink(bytesPerSecond: 4_000_000, oneWay: 2 * Self.millisecond, radio: ModelledLink.Radio())
    link.slows = (after: 10, bytesPerSecond: 1_000_000)
    let run = link.scroll(changed: Self.smallScroll, seconds: 16)
    #expect(run.worstDelay < 1_000)
    #expect(run.lastDelay < 110)
  }
}
