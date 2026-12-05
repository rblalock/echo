import Testing

@testable import EchoHost

struct SharpeningTests {
  private let screen = 3456 * 2234
  private let second: UInt64 = 1_000_000_000

  @Test("a coarse still picture is sharpened to QP 22, each step the finest within 150 ms of the link")
  func toSharp() {
    var quality = QualityRule()
    for _ in 0..<50 {
      quality.learn(bytes: 50_300, changed: screen, qp: 30)
    }
    var sharpening = Sharpening()
    sharpening.sent(qp: 40, area: screen, of: screen, at: 0)
    let budget = 2_000_000.0 * 0.15
    var steps: [UInt8] = []
    while let qp = sharpening.next(still: second / 2, now: second / 2, quality: quality, bytesPerSecond: 2_000_000) {
      let size = quality.predicted(changed: screen, qp: qp)
      #expect(size <= budget)
      steps.append(qp)
      sharpening.stepped(to: qp)
    }
    #expect(steps.last == Sharpening.sharp)
    #expect(steps == steps.sorted(by: >))
  }

  @Test("after a second still it goes to the finest on a fast link; on a slow one, to sharp in one step, no further")
  func toFinest() {
    var quality = QualityRule()
    for _ in 0..<50 {
      quality.learn(bytes: 50_300, changed: screen, qp: 30)
    }
    var fast = Sharpening()
    fast.sent(qp: 40, area: screen, of: screen, at: 0)
    fast.stepped(to: Sharpening.sharp)
    #expect(fast.next(still: second, now: second, quality: quality, bytesPerSecond: 20_000_000) == QualityRule.finest)
    var slow = Sharpening()
    slow.sent(qp: 40, area: screen, of: screen, at: 0)
    slow.stepped(to: Sharpening.sharp)
    #expect(slow.next(still: second, now: second, quality: quality, bytesPerSecond: 300_000) == nil)
    var coarse = Sharpening()
    coarse.sent(qp: 40, area: screen, of: screen, at: 0)
    #expect(coarse.next(still: second, now: second, quality: quality, bytesPerSecond: 100_000) == Sharpening.sharp)
  }

  @Test("a second after the picture went coarse it goes on to the finest, though a caret blinked since")
  func caretBlinking() {
    var quality = QualityRule()
    for _ in 0..<50 {
      quality.learn(bytes: 50_300, changed: screen, qp: 30)
    }
    var sharpening = Sharpening()
    sharpening.sent(qp: 40, area: screen, of: screen, at: 0)
    sharpening.stepped(to: Sharpening.sharp)
    // Still only 400 ms since the caret's last blink, but a second since the picture went coarse.
    let next = sharpening.next(still: 400_000_000, now: second, quality: quality, bytesPerSecond: 20_000_000)
    #expect(next == QualityRule.finest)
  }

  @Test("nothing goes again before the picture has been still for 300 ms, or when it was sent sharp")
  func notYet() {
    var sharpening = Sharpening()
    #expect(sharpening.next(still: second, now: second, quality: QualityRule(), bytesPerSecond: 4_000_000) == nil)
    sharpening.sent(qp: 22, area: screen, of: screen, at: 0)
    #expect(
      sharpening.next(still: second / 2, now: second / 2, quality: QualityRule(), bytesPerSecond: 4_000_000) == nil
    )
    sharpening.sent(qp: 40, area: screen, of: screen, at: 0)
    #expect(
      sharpening.next(
        still: Sharpening.stillFor - 1,
        now: Sharpening.stillFor - 1,
        quality: QualityRule(),
        bytesPerSecond: 4_000_000
      ) == nil
    )
  }

  @Test("a sharp change, like a blinking caret, leaves the coarse rest of the picture to be sharpened")
  func caret() {
    var sharpening = Sharpening()
    sharpening.sent(qp: 40, area: screen, of: screen, at: 0)
    sharpening.sent(qp: 18, area: 20 * 40, of: screen, at: 0)
    #expect(sharpening.coarse?.qp == 40)
    #expect(sharpening.coarse?.area == screen)
  }
}
