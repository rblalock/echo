import EchoLink
import Testing

struct SidePacingTests {
  @Test("a pace kept between transfers starts the next where the last left it")
  func keptBetweenTransfers() {
    let pacing = SidePacing()
    let first = pacing.begin(pause: { _ in }, cancelled: { false })
    // A second of pieces at the rate, under a steady 2 ms round trip probed every 50 ms: the rate climbs.
    for probe in 0..<20 {
      _ = first.sent(first.rate() / 20)
      pacing.heard(.milliseconds(2), at: UInt64(probe) * 50_000_000)
    }
    pacing.ended(.dropped, handed: 0, of: 0, over: .now)
    let left = first.rate()
    #expect(left > SidePace().bytesPerSecond)
    let next = pacing.begin(pause: { _ in }, cancelled: { false })
    #expect(next.rate() == left)
  }
}
