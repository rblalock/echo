import Foundation
import Testing

@testable import EchoLink

struct SealCounterTests {
  @Test("the serial reads zero only when there is none yet; a failure or bytes that aren't a serial are unknown")
  func serial() {
    #expect(SealCounter.serial(.absent, nil) == 0)
    #expect(SealCounter.serial(.found, Data([0, 0, 0, 0, 0, 0, 1, 2])) == 258)
    #expect(SealCounter.serial(.found, Data([1, 2])) == nil)
    #expect(SealCounter.serial(.found, nil) == nil)
    #expect(SealCounter.serial(.unreadable, nil) == nil)
  }
}
