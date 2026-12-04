import EchoLink
import EchoViewer
import Testing

@testable import EchoApp

@MainActor
struct VisitLoopTests {
  @Test("a visit disconnected while it waits to try again changes nothing more, and ends without an ending")
  func disconnectedWhileWaiting() async {
    var current = true
    var retried = 0
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { _ in current = false }, now: { .zero })
    let ending = await loop.run(
      isCurrent: { current },
      attempt: {
        attempts += 1
        return (.closed, .seconds(30))
      },
      watched: { Watching(name: "work") },
      retrying: { _ in retried += 1 }
    )
    #expect(ending == nil)
    #expect(attempts == 1)
    #expect(retried == 1)
  }

  @Test("a visit replaced while its link ends never reports how it ended")
  func replacedWhileEnding() async {
    var current = true
    let loop = VisitLoop(rule: ReconnectRule(), pause: { _ in }, now: { .zero })
    let ending = await loop.run(
      isCurrent: { current },
      attempt: {
        current = false
        return (.declined("work"), nil)
      },
      watched: { nil },
      retrying: { _ in Issue.record("a replaced visit retried") }
    )
    #expect(ending == nil)
  }

  @Test("a dropped visit tries again until two minutes after the drop, by the clock it is given")
  func triesForTwoMinutes() async {
    var time = Duration.zero
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: {
        attempts += 1
        return (.unreachable("work"), attempts == 1 ? .seconds(30) : nil)
      },
      watched: { Watching(name: "work") },
      retrying: { _ in }
    )
    #expect(ending == .cantReach(afterDrop: true))
    // The first try at once, then one every two seconds.
    #expect(attempts == 62)
  }

  @Test("a visit whose every connection gets in and drops at once still ends two minutes after the first drop")
  func flapping() async {
    var time = Duration.zero
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: {
        attempts += 1
        // In, but for no time at all, as a Mac that keeps ending the session at once.
        return (.garbled, .zero)
      },
      watched: { Watching(name: "work") },
      retrying: { _ in }
    )
    #expect(ending == .cantReach(afterDrop: true))
    // The first try at once, then one every two seconds, as for any drop: the two minutes never start again.
    #expect(attempts == 62)
  }

  @Test("a connection that lasted once in starts a new two minutes when it drops")
  func lastedStartsAgain() async {
    var time = Duration.zero
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: {
        attempts += 1
        // Tries in the first two minutes fail; the fifth gets in and lasts a minute; the rest fail.
        if attempts == 5 {
          time += .seconds(60)
          return (.closed, .seconds(60))
        }
        return (.unreachable("work"), attempts == 1 ? .seconds(30) : nil)
      },
      watched: { Watching(name: "work") },
      retrying: { _ in }
    )
    #expect(ending == .cantReach(afterDrop: true))
    // Four, then the one that lasted, then a fresh two minutes: one at once and sixty more.
    #expect(attempts == 5 + 1 + 60)
  }

  @Test("an end that follows Screen Recording off there is taken as a reopen, and the copy quitting there can't end it")
  func reopenLatch() async {
    var time = Duration.zero
    var attempts = 0
    var shown = Watching(name: "work")
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { attempts < 4 },
      attempt: {
        attempts += 1
        shown = Watching(name: "work")
        switch attempts {
        case 1:
          // Screen Recording was off there; turning it on makes Echo there quit, saying goodbye.
          shown.note(.screenRecordingOff)
          shown.note(.ended)
          return (.closed, .seconds(30))
        case 2:
          // The copy still quitting there lets this one in and says goodbye at once.
          shown.note(.ended)
          return (.closed, .zero)
        default:
          return (.unreachable("work"), nil)
        }
      },
      watched: { shown },
      retrying: { _ in }
    )
    #expect(ending == nil)
    #expect(attempts == 4)
  }

  @Test("a Mac that says goodbye again while Echo reopens there was stopped, before its hold on this one runs out")
  func goodbyeAgainIsStop() async {
    var time = Duration.zero
    var attempts = 0
    var shown = Watching(name: "work")
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: {
        attempts += 1
        shown = Watching(name: "work")
        if attempts == 1 {
          // Stop there while Screen Recording was off looks like a reopen.
          shown.note(.screenRecordingOff)
        }
        // Then every try is let in and turned away with a goodbye, as after a Stop.
        shown.note(.ended)
        return (.closed, attempts == 1 ? .seconds(30) : .zero)
      },
      watched: { shown },
      retrying: { _ in }
    )
    #expect(ending == .stopped)
    #expect(attempts == 3)
  }

  @Test("a connection that lasted after a reopen lets a Stop there end the visit")
  func stopAfterReopen() async {
    var time = Duration.zero
    var attempts = 0
    var shown = Watching(name: "work")
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: {
        attempts += 1
        shown = Watching(name: "work")
        if attempts == 1 {
          shown.note(.screenRecordingOff)
        }
        shown.note(.ended)
        return (.closed, .seconds(30))
      },
      watched: { shown },
      retrying: { _ in }
    )
    #expect(ending == .stopped)
    #expect(attempts == 2)
  }
}
