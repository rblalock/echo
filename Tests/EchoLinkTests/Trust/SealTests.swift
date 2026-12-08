import EchoTestSupport
import Testing

@testable import EchoLink

struct SealTests {
  @Test("a serial older than the one recorded, as a slower copy of Echo would record, never lowers it")
  func neverLowers() {
    let seal = TestSeal.make()
    seal.record(5)
    seal.record(3)
    #expect(seal.latest == 5)
  }
}
