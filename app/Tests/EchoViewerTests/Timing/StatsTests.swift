import EchoWire
import Foundation
import Testing

@testable import EchoViewer

struct StatsTests {
  private let millisecond: UInt64 = 1_000_000

  @Test("each stage is measured on one clock: the shared Mac's times move onto this Mac's by the offset")
  func stages() throws {
    let record = try Self.record(
      capturedAt: 10 * millisecond,
      encodedAt: 27 * millisecond,
      received: 1_036 * millisecond
    )
    let timing = FrameTiming(
      record,
      decoded: 1_041 * millisecond,
      presented: 1_049 * millisecond,
      offset: -1_000_000_000
    )
    #expect(timing.encode == .milliseconds(17))
    #expect(timing.network == .milliseconds(9))
    #expect(timing.decode == .milliseconds(5))
    #expect(timing.present == .milliseconds(8))
    #expect(timing.glass == .milliseconds(39))
  }

  @Test("a stage the clocks' small error makes negative counts as none")
  func negative() throws {
    let record = try Self.record(
      capturedAt: 100 * millisecond,
      encodedAt: 110 * millisecond,
      received: 100 * millisecond
    )
    let timing = FrameTiming(record, decoded: 101 * millisecond, presented: 102 * millisecond, offset: 0)
    #expect(timing.network == .zero)
  }

  @Test("frames older than five seconds are let go as new ones come, whether or not anyone reads the summary")
  func bounded() throws {
    var stats = Stats()
    for index in 0..<600 {
      stats.add(try Self.timing(presentedAt: (10_000 + UInt64(index) * 100) * millisecond, glass: 40 * millisecond))
    }
    #expect(stats.count <= 51)
  }

  @Test("percentiles cover five seconds, the rate one, and the slowest twentieth sets the 95th percentile")
  func windows() throws {
    var stats = Stats()
    let start: UInt64 = 10_000 * millisecond
    for index in 0..<40 {
      let at = start + UInt64(index) * 100 * millisecond
      let glass = index.isMultiple(of: 20) ? 900 * millisecond : 40 * millisecond
      stats.add(try Self.timing(presentedAt: at, glass: glass))
    }
    let latest = stats.summary(at: start + 3_950 * millisecond)
    let summary = try #require(latest)
    #expect(summary.framesPerSecond == 10)
    #expect(summary.glass == .milliseconds(40))
    #expect(summary.glassSlowest == .milliseconds(900))
    #expect(summary.late == 2)
  }

  @Test("sharpening steps show an old picture finer, so they stay out of glass to glass")
  func sharpening() throws {
    var stats = Stats()
    stats.add(try Self.timing(presentedAt: 2_000 * millisecond, glass: 40 * millisecond))
    stats.add(try Self.timing(presentedAt: 2_400 * millisecond, glass: 400 * millisecond, sharpening: true))
    let latest = stats.summary(at: 2_500 * millisecond)
    let summary = try #require(latest)
    #expect(summary.glassSlowest == .milliseconds(40))
    #expect(summary.framesPerSecond == 2)
  }

  @Test("before any frame there is no summary, rather than zeros that look like results")
  func empty() {
    var stats = Stats()
    let summary = stats.summary(at: 1)
    #expect(summary == nil)
  }

  private static func timing(presentedAt: UInt64, glass: UInt64, sharpening: Bool = false) throws -> FrameTiming {
    let record = try record(
      capturedAt: presentedAt - glass,
      encodedAt: presentedAt - glass,
      received: presentedAt,
      sharpening: sharpening
    )
    return FrameTiming(record, decoded: presentedAt, presented: presentedAt, offset: 0)
  }

  private static func record(
    capturedAt: UInt64,
    encodedAt: UInt64,
    received: UInt64,
    sharpening: Bool = false
  ) throws -> FrameRecord {
    let frame = try #require(
      Frame(
        id: 1,
        generation: 1,
        flags: sharpening ? .sharpening : [],
        qp: 30,
        capturedAt: capturedAt,
        encodedAt: encodedAt,
        parameterSets: [],
        units: Data(count: 1_000)
      )
    )
    return FrameRecord(frame, received: received)
  }
}
