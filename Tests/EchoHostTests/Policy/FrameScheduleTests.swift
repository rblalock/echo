import Testing

@testable import EchoHost

struct FrameScheduleTests {
  private let screen = 3456 * 2234
  private let millisecond: UInt64 = 1_000_000

  @Test("the first picture of a stream goes at once, as a key frame, and one encode is out at a time")
  func first() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: 1_000, at: 0)
    guard case .new(_, key: true) = schedule.next(at: 0) else {
      Issue.record("the first picture didn't go as a key frame")
      return
    }
    schedule.captured(changed: 1_000, at: 1)
    #expect(schedule.next(at: 1) == .wait(until: nil))
  }

  @Test("while the window is full the newest picture waits, and the acknowledgement lets it go")
  func window() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: screen, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 400_000, qp: 44, changed: screen, sharpened: false, key: true, at: 0)
    schedule.captured(changed: screen, at: 1)
    guard case .wait(let until) = schedule.next(at: 1) else {
      Issue.record("a picture went with the window full")
      return
    }
    #expect(until == Pacer.overdue)
    schedule.acknowledged(1, received: 500 * millisecond, at: 500 * millisecond)
    guard case .new(_, key: false) = schedule.next(at: 500 * millisecond) else {
      Issue.record("the acknowledgement didn't let the picture go")
      return
    }
  }

  @Test("a new stream keeps what was learned of the link, so its first picture isn't the coarsest")
  func restartKeepsLink() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.probed(20 * millisecond, oneWay: 0, at: 0)
    schedule.captured(changed: screen, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 400_000, qp: 44, changed: screen, sharpened: false, key: true, at: 0)
    schedule.acknowledged(1, received: 10 * millisecond, at: 20 * millisecond)
    schedule.captured(changed: screen, at: 1)
    _ = schedule.next(at: 20 * millisecond)
    // A second key frame, so what frames cost isn't learned from it: 4 MB received 160 ms after the first, 25 MB/s.
    let sent = 20 * millisecond
    schedule.encoded(id: 2, bytes: 4_000_000, qp: 44, changed: screen, sharpened: false, key: true, at: sent)
    schedule.acknowledged(2, received: 170 * millisecond, at: 180 * millisecond)
    schedule.restart(pixels: screen)
    schedule.captured(changed: screen, at: 200 * millisecond)
    guard case .new(let qp, key: true) = schedule.next(at: 200 * millisecond) else {
      Issue.record("the new stream's first picture didn't go")
      return
    }
    #expect(qp < QualityRule.coarsest)
  }

  @Test("a still coarse picture is sharpened once it has been still long enough, and says when that will be")
  func sharpens() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: screen, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 20_000, qp: 44, changed: screen, sharpened: false, key: true, at: 0)
    schedule.acknowledged(1, received: 10 * millisecond, at: 20 * millisecond)
    #expect(schedule.next(at: 100 * millisecond) == .wait(until: Sharpening.stillFor))
    // On this slow link no step of four QP fits 150 ms of it, so the picture goes to sharp a second after it went.
    #expect(schedule.next(at: Sharpening.stillFor) == .wait(until: Sharpening.longStill))
    #expect(schedule.next(at: Sharpening.longStill) == .sharpen(qp: Sharpening.sharp))
  }

  @Test("a picture whose encode failed waits again, as a key frame if it was one")
  func failed() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: 1_000, at: 0)
    let step = schedule.next(at: 0)
    schedule.failed(step, changed: 1_000)
    guard case .new(_, key: true) = schedule.next(at: 1) else {
      Issue.record("the failed picture didn't go again")
      return
    }
  }

  @Test("a key frame asked for while the screen is still goes at once, rather than waiting for something to move")
  func keyFrameWhenStill() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: screen, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 40_000, qp: 30, changed: screen, sharpened: false, key: true, at: 0)
    schedule.acknowledged(1, received: millisecond, at: millisecond)
    schedule.requestKeyFrame()
    guard case .new(_, key: true) = schedule.next(at: 2 * millisecond) else {
      Issue.record("the key frame waited for the screen to change")
      return
    }
  }

  @Test("a frame that never left, on a still screen, is followed at once by a key frame, not a sharpening step")
  func droppedWhenStill() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: screen, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 40_000, qp: 30, changed: screen, sharpened: false, key: true, at: 0)
    schedule.dropped(1)
    guard case .new(_, key: true) = schedule.next(at: millisecond) else {
      Issue.record("no key frame followed the dropped one")
      return
    }
  }

  @Test("a frame that never left makes the next one a key frame")
  func dropped() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: 1_000, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 2_000, qp: 18, changed: 1_000, sharpened: false, key: true, at: 0)
    schedule.dropped(1)
    schedule.captured(changed: 1_000, at: 1)
    guard case .new(_, key: true) = schedule.next(at: 1) else {
      Issue.record("the next frame wasn't a key frame")
      return
    }
  }

  @Test("side bytes that left are counted in what the link delivered")
  func sideBytes() {
    // 15 KB frames every 10 ms on a 10 ms path, and as many side bytes beside each when `beside`.
    func delivered(beside: Bool) -> Int? {
      var schedule = FrameSchedule(pixels: screen)
      let path = 10 * millisecond
      for index in UInt64(0)..<20 {
        let at = index * 10 * millisecond
        schedule.probed(2 * path, oneWay: path, at: at)
        schedule.captured(changed: screen / 100, at: at)
        _ = schedule.next(at: at)
        let id = UInt32(index + 1)
        schedule.encoded(id: id, bytes: 15_000, qp: 30, changed: screen / 100, sharpened: false, key: false, at: at)
        if beside {
          schedule.sideSent(15_000, at: at + 5 * millisecond)
        }
        schedule.acknowledged(id, received: at + path, at: at + 2 * path)
      }
      return schedule.delivered
    }
    let alone = delivered(beside: false) ?? 0
    #expect(alone > 0)
    #expect(delivered(beside: true) == 2 * alone)
  }

  @Test("a picture kept for the next session sends nothing until that session says what it shows, then a key frame")
  func keptForNextSession() {
    var schedule = FrameSchedule(pixels: screen)
    schedule.captured(changed: 1_000, at: 0)
    _ = schedule.next(at: 0)
    schedule.encoded(id: 1, bytes: 10_000, qp: 30, changed: 1_000, sharpened: false, key: true, at: 0)
    schedule.linkChanged()
    schedule.captured(changed: 1_000, at: millisecond)
    #expect(schedule.next(at: millisecond) == .wait(until: nil))
    schedule.viewerShows()
    guard case .new(_, key: true) = schedule.next(at: 2 * millisecond) else {
      Issue.record("the next session's first frame wasn't a key frame")
      return
    }
  }
}
