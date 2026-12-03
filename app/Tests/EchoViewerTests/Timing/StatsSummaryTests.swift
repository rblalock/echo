import Testing

@testable import EchoViewer

struct StatsSummaryTests {
  @Test("a second's Shown line gives frames a second, each stage in whole milliseconds, data a second, QP and late")
  func logLine() {
    let summary = StatsSummary(
      framesPerSecond: 58,
      glass: .microseconds(41_400),
      glassSlowest: .milliseconds(63),
      late: 1,
      encode: .milliseconds(6),
      network: nil,
      decode: .microseconds(1_600),
      present: .milliseconds(8),
      bytesPerSecond: 2_100_000,
      qp: 24
    )
    #expect(
      summary.logLine
        == "58 fps, glass 41 ms, slowest 63 ms, encode 6 ms, network -, decode 2 ms, present 8 ms, 2100 KB/s, QP 24, late 1"
    )
  }
}
