import Testing

@testable import EchoHost

struct InputGateTests {
  @Test("input stopping is counted as control goes, the screen locks or the session ends here, once each time it stops")
  func stopsCounted() {
    let gate = InputGate(true)
    gate.set(true)
    gate.lock(false)
    #expect(gate.stops == 0)
    gate.set(false)
    gate.set(false)
    #expect(gate.stops == 1)
    gate.set(true)
    gate.lock(true)
    gate.lock(true)
    #expect(gate.stops == 2)
    gate.withdraw()
    gate.withdraw()
    #expect(gate.stops == 3)
  }
}
