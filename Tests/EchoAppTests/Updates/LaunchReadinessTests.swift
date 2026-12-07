import Testing

@testable import EchoApp

struct LaunchReadinessTests {
  @Test("a new copy takes over once it has launched and acknowledged, in either order, and fails once it ends")
  func readiness() {
    #expect(LaunchReadiness.of(launched: true, ended: false, acknowledged: false) == .waiting)
    #expect(LaunchReadiness.of(launched: false, ended: false, acknowledged: true) == .waiting)
    #expect(LaunchReadiness.of(launched: true, ended: false, acknowledged: true) == .ready)
    #expect(LaunchReadiness.of(launched: true, ended: true, acknowledged: true) == .failed)
  }
}
