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
    let early = tally.line(
      at: 900 * Self.millisecond,
      rate: 3_000_000,
      delivered: nil,
      cuts: 0,
      roundTrip: nil,
      usual: nil,
      size: "-"
    )
    #expect(early == nil)
    let line = tally.line(
      at: 1_000 * Self.millisecond,
      rate: 3_000_000,
      delivered: 2_400_000,
      cuts: 3,
      roundTrip: 5 * Self.millisecond,
      usual: 120 * Self.millisecond,
      size: "a"
    )
    let sent = "2 frames (1 sharpening), 100 KB, QP 25, encode 15 ms at a"
    let link = "link 3000 KB/s (delivered 2400 KB/s, 3 cuts), round trip 5 ms (usual 120 ms)"
    #expect(line == "2 captures, \(sent), \(link)")
    let after = tally.line(
      at: 3_000 * Self.millisecond,
      rate: 3_000_000,
      delivered: nil,
      cuts: 3,
      roundTrip: nil,
      usual: nil,
      size: "-"
    )
    #expect(after == nil)
  }

  @Test("each line counts the cuts of its own second, not all since the stream began")
  func cutsPerLine() {
    var tally = PictureTally()
    tally.sent(bytes: 1_000, qp: 30, sharpening: false, encoding: 0, at: 0)
    let second = 1_000 * Self.millisecond
    _ = tally.line(at: second, rate: 1, delivered: nil, cuts: 3, roundTrip: nil, usual: nil, size: "-")
    tally.sent(bytes: 1_000, qp: 30, sharpening: false, encoding: 0, at: 2 * second)
    let line = tally.line(at: 3 * second, rate: 1, delivered: nil, cuts: 5, roundTrip: nil, usual: nil, size: "-")
    #expect(line?.contains("2 cuts") == true)
  }
}
