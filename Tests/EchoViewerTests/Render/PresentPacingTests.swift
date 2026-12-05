import Testing

@testable import EchoViewer

struct PresentPacingTests {
  private static let millisecond: UInt64 = 1_000_000
  private static let refresh = PresentPacing<Int>.fastest

  @Test("a picture draws at once when nothing is on its way to the screen")
  func atOnce() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.ready(1, at: 0) == 1)
    #expect(pacing.presented(at: 10 * Self.millisecond, landed: nil) == nil)
    #expect(pacing.ready(2, at: 12 * Self.millisecond) == 2)
  }

  @Test("pictures that come within a refresh of the last wait, the newest replacing the older, and go when it lands")
  func newestWaits() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.ready(1, at: 0) == 1)
    #expect(pacing.ready(2, at: 3 * Self.millisecond) == nil)
    #expect(pacing.ready(3, at: 5 * Self.millisecond) == nil)
    #expect(pacing.presented(at: 7 * Self.millisecond, landed: nil) == 3)
  }

  @Test("a refresh after the last went, the next goes though the last hasn't landed, so the rate never halves")
  func refreshPassed() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.ready(1, at: 0) == 1)
    #expect(pacing.ready(2, at: Self.refresh) == 2)
  }

  @Test("a picture that waits says when to wake, and goes then if nothing else happened")
  func wakes() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.wakeAt == nil)
    #expect(pacing.ready(1, at: 0) == 1)
    #expect(pacing.ready(2, at: 5 * Self.millisecond) == nil)
    #expect(pacing.wakeAt == Self.refresh)
    #expect(pacing.due(at: 6 * Self.millisecond) == nil)
    #expect(pacing.due(at: Self.refresh) == 2)
    #expect(pacing.wakeAt == nil)
  }

  @Test("a wake-up that comes before the waiting picture's time is set again for it, so no picture is left waiting")
  func wakesAgain() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.ready(1, at: 0) == 1)
    #expect(pacing.ready(2, at: 3 * Self.millisecond) == nil)
    #expect(pacing.wakeToSet() == Self.refresh)
    #expect(pacing.wakeToSet() == nil)
    #expect(pacing.presented(at: 5 * Self.millisecond, landed: nil) == 2)
    #expect(pacing.ready(3, at: 7 * Self.millisecond) == nil)
    #expect(pacing.wakeToSet() == nil)
    #expect(pacing.due(at: Self.refresh) == nil)
    #expect(pacing.wakeToSet() == 5 * Self.millisecond + Self.refresh)
    #expect(pacing.due(at: 5 * Self.millisecond + Self.refresh) == 3)
    #expect(pacing.wakeToSet() == nil)
  }

  @Test("a picture whose time is earlier than the wake-up already set gets its own, so it isn't drawn late")
  func wakesSooner() {
    var pacing = PresentPacing<Int>()
    let sixty: UInt64 = 16_666_667
    var landed: UInt64 = 0
    for step: UInt64 in 0..<4 {
      _ = pacing.ready(Int(step), at: landed)
      landed += sixty
      _ = pacing.presented(at: landed, landed: landed)
    }
    #expect(pacing.ready(10, at: landed + 5 * Self.millisecond) == 10)
    #expect(pacing.ready(11, at: landed + 6 * Self.millisecond) == nil)
    #expect(pacing.wakeToSet() == landed + 5 * Self.millisecond + sixty)
    // The first 120 Hz gap teaches a shorter refresh, so the next picture's time comes before the wake-up set.
    #expect(pacing.presented(at: landed + Self.refresh, landed: landed + Self.refresh) == 11)
    #expect(pacing.ready(12, at: landed + 9 * Self.millisecond) == nil)
    #expect(pacing.wakeToSet() == landed + 2 * Self.refresh)
  }

  @Test("a picture that couldn't be drawn holds nothing back")
  func notDrawn() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.ready(1, at: 0) == 1)
    pacing.notDrawn()
    #expect(pacing.ready(2, at: Self.millisecond) == 2)
  }

  @Test("the refresh is learned from when presents land, so a 60 Hz display isn't sent two pictures a refresh")
  func learnsRefresh() {
    var pacing = PresentPacing<Int>()
    #expect(pacing.interval == PresentPacing<Int>.fastest)
    let sixty: UInt64 = 16_666_667
    var landed: UInt64 = 0
    for step: UInt64 in 0..<4 {
      _ = pacing.ready(Int(step), at: landed)
      landed += sixty
      _ = pacing.presented(at: landed, landed: landed)
    }
    #expect(pacing.interval == sixty)
    // A pause between pictures teaches nothing.
    _ = pacing.presented(at: landed + 500 * Self.millisecond, landed: landed + 500 * Self.millisecond)
    #expect(pacing.interval == sixty)
  }
}
