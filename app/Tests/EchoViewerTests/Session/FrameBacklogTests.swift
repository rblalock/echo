import Testing

@testable import EchoViewer

struct FrameBacklogTests {
  @Test("after a stall, the frames of a burst are passed over until only one waits behind, then drawn")
  func burst() {
    let backlog = FrameBacklog()
    for _ in 0..<4 {
      backlog.arrived()
    }
    #expect([backlog.take(), backlog.take(), backlog.take(), backlog.take()] == [false, false, true, true])
  }

  @Test("two frames the network delivered together are both drawn")
  func pair() {
    let backlog = FrameBacklog()
    backlog.arrived()
    backlog.arrived()
    #expect([backlog.take(), backlog.take()] == [true, true])
  }
}
