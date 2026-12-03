import Testing

@testable import EchoHost

struct PictureTallyTests {
  private static let millisecond: UInt64 = 1_000_000

  @Test("a second of frames gives one line: captures, frames, sharpening steps, bytes, QP, encode time and the link")
  func line() {
    var tally = PictureTally()
    tally.captured()
    tally.captured()
    tally.sent(bytes: 40_000, qp: 30, sharpening: false, encoding: 10 * Self.millisecond, at: 0)
    tally.sent(bytes: 60_000, qp: 20, sharpening: true, encoding: 20 * Self.millisecond, at: 500 * Self.millisecond)
    #expect(tally.line(at: 900 * Self.millisecond, rate: 3_000_000, roundTrip: nil, size: "-") == nil)
    let line = tally.line(at: 1_000 * Self.millisecond, rate: 3_000_000, roundTrip: 20 * Self.millisecond, size: "a")
    let sent = "2 frames (1 sharpening), 100 KB, QP 25, encode 15 ms at a"
    #expect(line == "2 captures, \(sent), link 3000 KB/s, round trip 20 ms")
    #expect(tally.line(at: 3_000 * Self.millisecond, rate: 3_000_000, roundTrip: nil, size: "-") == nil)
  }
}
