import CryptoKit
import EchoLink
import EchoTestSupport
import Foundation
import Testing

@testable import EchoViewer

struct VisitLoopTests {
  @Test("a visit disconnected while it waits to try again changes nothing more, and ends without an ending")
  func disconnectedWhileWaiting() async {
    var current = true
    var retried = 0
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { _ in current = false }, now: { .zero })
    let ending = await loop.run(
      isCurrent: { current },
      attempt: { _ in
        attempts += 1
        return .ended(.closed, inFor: .seconds(30))
      },
      watched: { Watching(name: "work") },
      pausing: { _ in retried += 1 }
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
      attempt: { _ in
        current = false
        return .ended(.declined("work"), inFor: nil)
      },
      watched: { nil },
      pausing: { _ in Issue.record("a replaced visit paused") }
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
      attempt: { _ in
        attempts += 1
        return .ended(.unreachable("work"), inFor: attempts == 1 ? .seconds(30) : nil)
      },
      watched: { Watching(name: "work") },
      pausing: { _ in }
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
      attempt: { _ in
        attempts += 1
        // In, but for no time at all, as a Mac that keeps ending the session at once.
        return .ended(.garbled, inFor: .zero)
      },
      watched: { Watching(name: "work") },
      pausing: { _ in }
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
      attempt: { _ in
        attempts += 1
        // Tries in the first two minutes fail; the fifth gets in and lasts a minute; the rest fail.
        if attempts == 5 {
          time += .seconds(60)
          return .ended(.closed, inFor: .seconds(60))
        }
        return .ended(.unreachable("work"), inFor: attempts == 1 ? .seconds(30) : nil)
      },
      watched: { Watching(name: "work") },
      pausing: { _ in }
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
      attempt: { _ in
        attempts += 1
        shown = Watching(name: "work")
        switch attempts {
        case 1:
          // Screen Recording was off there; turning it on makes Echo there quit, saying goodbye.
          shown.note(.screenRecordingOff)
          shown.note(.ended)
          return .ended(.closed, inFor: .seconds(30))
        case 2:
          // The copy still quitting there lets this one in and says goodbye at once.
          shown.note(.ended)
          return .ended(.closed, inFor: .zero)
        default:
          return .ended(.unreachable("work"), inFor: nil)
        }
      },
      watched: { shown },
      pausing: { _ in }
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
      attempt: { _ in
        attempts += 1
        shown = Watching(name: "work")
        if attempts == 1 {
          // Stop there while Screen Recording was off looks like a reopen.
          shown.note(.screenRecordingOff)
        }
        // Then every try is let in and turned away with a goodbye, as after a Stop.
        shown.note(.ended)
        return .ended(.closed, inFor: attempts == 1 ? .seconds(30) : .zero)
      },
      watched: { shown },
      pausing: { _ in }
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
      attempt: { _ in
        attempts += 1
        shown = Watching(name: "work")
        if attempts == 1 {
          shown.note(.screenRecordingOff)
        }
        shown.note(.ended)
        return .ended(.closed, inFor: .seconds(30))
      },
      watched: { shown },
      pausing: { _ in }
    )
    #expect(ending == .stopped)
    #expect(attempts == 2)
  }

  @Test("a session that hands over is followed at once by one on the standby it found, the picture paused meanwhile")
  func handsOver() async {
    let host = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
    let (standby, _, close) = Link.memoryPair(
      viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
      host: host
    )
    var given: [KeyHash?] = []
    var paused = 0
    var waited = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { _ in waited += 1 }, now: { .zero })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: { link in
        given.append(link?.peer)
        return given.count == 1 ? .handedOver(standby, inFor: .seconds(30)) : .ended(.declined("work"), inFor: nil)
      },
      watched: { Watching(name: "work") },
      pausing: { _ in paused += 1 }
    )
    #expect(ending == .notApproved)
    #expect(given == [nil, host])
    #expect(paused == 1)
    #expect(waited == 0)
    close()
  }

  @Test("a session that hands over at once counts as a drop, so standbys that keep going silent end in two minutes")
  func handsOverForEver() async {
    let host = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
    let viewer = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
    let (standby, _, close) = Link.memoryPair(viewer: viewer, host: host)
    var time = Duration.zero
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: { _ in
        attempts += 1
        time += .milliseconds(1_750)
        return .handedOver(standby, inFor: .milliseconds(1_750))
      },
      watched: { Watching(name: "work") },
      pausing: { _ in }
    )
    #expect(ending == .cantReach(afterDrop: true))
    #expect(attempts < 80)
    close()
  }

  @Test("a session that lasted and then handed over starts the two minutes afresh for a drop that follows")
  func handOverAfterLasting() async {
    let host = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
    let viewer = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
    let (standby, _, close) = Link.memoryPair(viewer: viewer, host: host)
    var time = Duration.zero
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { attempts < 4 },
      attempt: { _ in
        attempts += 1
        switch attempts {
        case 1:
          return .ended(.closed, inFor: .zero)
        case 2:
          time += .seconds(3_600)
          return .handedOver(standby, inFor: .seconds(3_600))
        default:
          return .ended(.unreachable("work"), inFor: nil)
        }
      },
      watched: { Watching(name: "work") },
      pausing: { _ in }
    )
    #expect(ending == nil)
    #expect(attempts == 4)
    close()
  }

  @Test("a link given up again and again after answering nothing ends the visit two minutes after the first")
  func givenUpAgain() async {
    var time = Duration.zero
    var attempts = 0
    let loop = VisitLoop(rule: ReconnectRule(), pause: { time += $0 }, now: { time })
    let ending = await loop.run(
      isCurrent: { true },
      attempt: { _ in
        attempts += 1
        time += .seconds(5)
        return attempts == 1 ? .ended(.closed, inFor: .seconds(30)) : .givenUp(inFor: .zero)
      },
      watched: { Watching(name: "work") },
      pausing: { _ in }
    )
    #expect(ending == .cantReach(afterDrop: true))
    #expect(attempts < 25)
  }
}
