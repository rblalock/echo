import EchoWire
import Testing

@testable import EchoHost

struct InputFreshnessTests {
  private static let millisecond: UInt64 = 1_000_000

  private static func key(down: Bool = true, sent: UInt64) throws -> InputMessage {
    InputMessage.key(try #require(Key(code: 0x31, down: down, modifiers: [])))
      .stamped(sent)
  }

  // Which of these arrivals are posted, in order.
  private static func admitted(_ arrivals: [(InputMessage, arrived: UInt64)]) -> [Bool] {
    var freshness = InputFreshness()
    return arrivals.map { freshness.admits($0.0, arrived: $0.arrived) }
  }

  @Test("input arriving with the link's usual delay is posted, whatever the two clocks read")
  func usual() throws {
    let offset: UInt64 = 9_000_000_000_000
    let steps = UInt64(0)..<20
    let arrivals = try steps.map { step in
      let sent = step * 100 * Self.millisecond
      let delay = (step % 3 == 0 ? 300 : 20) * Self.millisecond
      return (try Self.key(sent: sent), arrived: sent &+ offset &+ delay)
    }
    #expect(Self.admitted(arrivals) == Array(repeating: true, count: 20))
  }

  @Test("input that waited out a stall isn't posted, but a key going up still is, so nothing stays down")
  func stalled() throws {
    let after = 5_000 * Self.millisecond
    let arrivals = [
      (try Self.key(sent: 0), arrived: 20 * Self.millisecond),
      (try Self.key(sent: 100 * Self.millisecond), arrived: after),
      (try Self.key(down: false, sent: 200 * Self.millisecond), arrived: after),
      (try Self.key(sent: after), arrived: after + 20 * Self.millisecond),
    ]
    #expect(Self.admitted(arrivals) == [true, false, true, true])
  }

  @Test("a clock that wraps around zero between the two Macs is still judged by the delay")
  func wrapped() throws {
    let sent = UInt64.max - 10 * Self.millisecond
    let arrivals = [
      (try Self.key(sent: sent), arrived: 10 * Self.millisecond),
      (try Self.key(sent: sent &+ Self.millisecond), arrived: 11 * Self.millisecond),
      (try Self.key(sent: sent &+ 2 * Self.millisecond), arrived: 3_000 * Self.millisecond),
    ]
    #expect(Self.admitted(arrivals) == [true, true, false])
  }

  @Test("a path that becomes slower for good is followed after a minute, but a stall never becomes the usual")
  func renewed() throws {
    var arrivals = [(try Self.key(sent: 0), arrived: 10 * Self.millisecond)]
    var at: UInt64 = 0
    // Relayed now: 900 ms slower, still under the limit, for over a minute.
    for _ in 0...61 {
      at += 1_000 * Self.millisecond
      arrivals.append((try Self.key(sent: at), arrived: at + 910 * Self.millisecond))
    }
    // Another 900 ms is judged against the new path, not the old one; a stall is still late.
    at += 1_000 * Self.millisecond
    arrivals.append((try Self.key(sent: at), arrived: at + 1_810 * Self.millisecond))
    arrivals.append((try Self.key(sent: at), arrived: at + 5_000 * Self.millisecond))
    #expect(Self.admitted(arrivals) == Array(repeating: true, count: 64) + [false])
  }

  @Test("acknowledgements, letting go and copied text are never held back")
  func untimed() {
    let arrivals: [(InputMessage, arrived: UInt64)] = [
      (.letGo(LetGo()), arrived: 0),
      (.frameAck(FrameAck(id: 1, received: 0)), arrived: UInt64.max),
    ]
    #expect(Self.admitted(arrivals) == [true, true])
  }

  @Test("a session's first input is judged against the picture's acknowledgements, so a stall at the start is caught")
  func firstInputJudged() throws {
    var freshness = InputFreshness()
    freshness.heard(FrameAck(id: 1, received: 0), arrived: 20 * Self.millisecond)
    let late = freshness.admits(try Self.key(sent: 500 * Self.millisecond), arrived: 10_000 * Self.millisecond)
    let fresh = freshness.admits(try Self.key(sent: 10_000 * Self.millisecond), arrived: 10_020 * Self.millisecond)
    #expect([late, fresh] == [false, true])
  }

  @Test("after the viewer's clock jumps, as when its Mac sleeps, input is posted again once a second has gone by")
  func clockJumped() throws {
    let slept = 10_000 * Self.millisecond
    var arrivals = [(try Self.key(sent: 0), arrived: 20 * Self.millisecond)]
    // The viewer's clock stood still for ten seconds, so everything it sends now looks ten seconds late.
    for step: UInt64 in 1...15 {
      let at = slept + step * 100 * Self.millisecond
      arrivals.append((try Self.key(sent: at - slept), arrived: at + 20 * Self.millisecond))
    }
    // The first second after waking is dropped, as a backlog would be; then the new delay is the usual one.
    let expected = [true] + Array(repeating: false, count: 10) + Array(repeating: true, count: 5)
    #expect(Self.admitted(arrivals) == expected)
  }

  @Test("a stall's backlog, arriving all at once, never becomes the usual delay")
  func backlogNotUsual() throws {
    let after = 5_000 * Self.millisecond
    var arrivals = [(try Self.key(sent: 0), arrived: 20 * Self.millisecond)]
    for step: UInt64 in 1...40 {
      arrivals.append((try Self.key(sent: step * 50 * Self.millisecond), arrived: after + step * 1_000))
    }
    #expect(Self.admitted(arrivals) == [true] + Array(repeating: false, count: 40))
  }

  @Test("the end of a scroll gesture or of its coasting is posted even late, so no scroll stays mid-gesture")
  func scrollEnds() throws {
    let ended = InputMessage.scroll(Scroll(dx: 0, dy: 0, lines: false, phase: .ended, momentum: .none))
    let coasted = InputMessage.scroll(Scroll(dx: 0, dy: 0, lines: false, phase: .none, momentum: .ended))
    let moving = InputMessage.scroll(Scroll(dx: 0, dy: 5, lines: false, phase: .changed, momentum: .none))
    let arrivals = [
      (InputMessage.letGo(LetGo()), arrived: 0),
      (try Self.key(sent: 0), arrived: 20 * Self.millisecond),
      (ended.stamped(100 * Self.millisecond), arrived: 5_000 * Self.millisecond),
      (coasted.stamped(100 * Self.millisecond), arrived: 5_000 * Self.millisecond),
      (moving.stamped(100 * Self.millisecond), arrived: 5_000 * Self.millisecond),
    ]
    #expect(Self.admitted(arrivals) == [true, true, true, true, false])
  }
}
