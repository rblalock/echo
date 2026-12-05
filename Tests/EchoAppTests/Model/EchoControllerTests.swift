import Testing

@testable import EchoApp

@MainActor
struct EchoControllerTests {
  @Test("Echo's windows drop posted input while sharing, and until every service switched off has stopped")
  func guarding() {
    #expect(EchoController.guarding(sharing: true, stopsUnderway: 0))
    #expect(EchoController.guarding(sharing: false, stopsUnderway: 1))
    #expect(!EchoController.guarding(sharing: false, stopsUnderway: 0))
  }
}
