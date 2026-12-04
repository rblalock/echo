import Foundation
import Testing

@testable import EchoApp

@MainActor
struct GuideProgressTests {
  private let both: Set<Permission> = [.accessibility, .screenRecording]

  @Test("the guide takes the first permission still off that this place needs")
  func first() {
    let off: [Permission: Bool] = [.accessibility: false, .screenRecording: false]
    #expect(GuideProgress.next(after: nil, needed: both, states: off) == .accessibility)
    #expect(GuideProgress.next(after: nil, needed: [.screenRecording], states: off) == .screenRecording)
    #expect(GuideProgress.next(after: nil, needed: both, states: [.accessibility: true]) == .screenRecording)
  }

  @Test("it moves on to the next one off, then ends")
  func movesOn() {
    let accessibilityOn: [Permission: Bool] = [.accessibility: true, .screenRecording: false]
    #expect(GuideProgress.next(after: .accessibility, needed: both, states: accessibilityOn) == .screenRecording)
    #expect(GuideProgress.next(after: .screenRecording, needed: both, states: [.accessibility: true]) == nil)
    #expect(GuideProgress.next(after: .accessibility, needed: [.accessibility], states: accessibilityOn) == nil)
  }

  @Test("a landed drop ticks the drag step and takes an old entry as removed")
  func dropLanded() {
    var progress = GuideProgress(permission: .accessibility, stale: true)
    progress.dropLanded()
    #expect(progress == GuideProgress(permission: .accessibility, dropped: true))
  }

  @Test("a change notice that leaves Accessibility off means an old entry")
  func noticed() {
    var off = GuideProgress(permission: .accessibility, dropped: true)
    off.read(on: false, quietNotice: true)
    #expect(off == GuideProgress(permission: .accessibility, stale: true))
    var on = GuideProgress(permission: .accessibility)
    on.read(on: true, quietNotice: true)
    #expect(on == GuideProgress(permission: .accessibility, done: true))
  }

  @Test("no notice, Screen Recording's guide, or a permission already on is never taken as an old entry")
  func notStale() {
    var waiting = GuideProgress(permission: .accessibility, dropped: true)
    waiting.read(on: false, quietNotice: false)
    #expect(waiting == GuideProgress(permission: .accessibility, dropped: true))
    var recording = GuideProgress(permission: .screenRecording, dropped: true)
    recording.read(on: false, quietNotice: true)
    #expect(recording == GuideProgress(permission: .screenRecording, dropped: true))
    var done = GuideProgress(permission: .accessibility, done: true)
    done.read(on: false, quietNotice: true)
    #expect(done == GuideProgress(permission: .accessibility, done: true))
  }

  @Test(
    "reopening after a landed drop with Screen Recording still off means an old entry; reopening without a drop starts over"
  )
  func resumedOff() {
    let dropped = GuideMark(permission: .screenRecording, origin: .setup, dropped: true, at: .now)
    #expect(GuideProgress.resumed(dropped, on: false) == GuideProgress(permission: .screenRecording, stale: true))
    let plain = GuideMark(permission: .screenRecording, origin: .setup, dropped: false, at: .now)
    #expect(GuideProgress.resumed(plain, on: false) == GuideProgress(permission: .screenRecording))
  }

  @Test("Accessibility picked up after a relaunch goes on where it was, as reopening changes nothing for it")
  func resumedAccessibility() {
    let dropped = GuideMark(permission: .accessibility, origin: .settings, dropped: true, at: .now)
    #expect(GuideProgress.resumed(dropped, on: false) == GuideProgress(permission: .accessibility, dropped: true))
  }

  @Test("reopening with Screen Recording on is done")
  func resumedOn() {
    let mark = GuideMark(permission: .screenRecording, origin: .settings, dropped: true, at: .now)
    #expect(GuideProgress.resumed(mark, on: true) == GuideProgress(permission: .screenRecording, done: true))
  }
}
