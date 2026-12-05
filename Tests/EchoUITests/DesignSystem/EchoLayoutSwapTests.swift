import CoreGraphics
import Testing

@testable import EchoUI

struct EchoLayoutSwapTests {
  @Test("the disc and the ring trade places along one line, meeting half way")
  func centres() {
    let rest = EchoLayout.centres(swap: 0)
    #expect(rest.front == EchoLayout.front)
    #expect(rest.behind == EchoLayout.behind)
    let swapped = EchoLayout.centres(swap: 1)
    #expect(swapped.front == EchoLayout.behind)
    #expect(swapped.behind == EchoLayout.front)
    let half = EchoLayout.centres(swap: 0.5)
    #expect(half.front == CGPoint(x: 50, y: 50))
    #expect(half.behind == CGPoint(x: 50, y: 50))
    for swap in [-0.1, 0.25, 0.75, 1.1] {
      let centres = EchoLayout.centres(swap: swap)
      #expect(centres.front.y == 50)
      #expect(centres.behind.y == 50)
    }
  }
}
