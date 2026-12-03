import Testing

@testable import EchoHost

/// The whole schedule against modelled links, so every tuning rule together keeps the frame rate, delay and quality a
/// scroll had when they were set.
struct ModelledLinkTests {
  private static let millisecond: UInt64 = 1_000_000
  // A 2400 × 1600 region scrolling: every capture changes all of it.
  private static let scroll = 2400 * 1600

  @Test("on a fast local network a scroll goes at 60 frames a second, sharp")
  func localNetwork() {
    let run = ModelledLink(bytesPerSecond: 50_000_000, oneWay: Self.millisecond)
      .scroll(changed: Self.scroll, seconds: 6)
    #expect(run.framesPerSecond >= 55)
    #expect(run.qp <= 22)
    #expect(run.delay < 40)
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
}
