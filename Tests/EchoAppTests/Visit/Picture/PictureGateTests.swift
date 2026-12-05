import Testing

@testable import EchoApp

@MainActor
struct PictureGateTests {
  @Test("a session's pictures are dropped once its session ended, or once its visit's gate shut")
  func shutGatesDrop() {
    let visit = PictureGate()
    let ended = PictureGate(within: visit)
    let next = PictureGate(within: visit)
    ended.shut()
    var drawn: [String] = []
    #expect(!ended.passes { drawn.append("ended") })
    #expect(next.passes { drawn.append("next") })
    visit.shut()
    #expect(!next.passes { drawn.append("after the visit") })
    #expect(drawn == ["next"])
  }
}
