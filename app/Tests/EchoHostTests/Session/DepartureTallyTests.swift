import Testing

@testable import EchoHost

struct DepartureTallyTests {
  private static let millisecond: UInt64 = 1_000_000

  @Test("a second's line says the longest wait and handing, and how the frames clumped as they left")
  func line() {
    var tally = DepartureTally()
    let ms = Self.millisecond
    tally.left(encodedAt: 0, handing: 2 * ms, handed: 3 * ms)
    tally.left(encodedAt: 20 * ms, handing: 21 * ms, handed: 21 * ms)
    tally.left(encodedAt: 22 * ms, handing: 30 * ms, handed: 31 * ms)
    tally.left(encodedAt: 25 * ms, handing: 32 * ms, handed: 40 * ms)
    tally.left(encodedAt: 60 * ms, handing: 60 * ms, handed: 60 * ms)
    #expect(tally.line(at: 500 * ms) == nil)
    #expect(
      tally.line(at: 1_002 * ms)
        == "5 frames, waited up to 8 ms to leave, handing up to 8 ms, clumps of 1/2/3/4+: 2/1/0/0"
    )
  }

  @Test("each line counts afresh")
  func afresh() {
    var tally = DepartureTally()
    tally.left(encodedAt: 0, handing: 0, handed: 0)
    _ = tally.line(at: 2_000 * Self.millisecond)
    #expect(tally.line(at: 4_000 * Self.millisecond) == nil)
  }
}
