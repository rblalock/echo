import EchoTestSupport
import Foundation
import Testing

@testable import EchoApp

struct ChildProcessTests {
  @Test("cancelling an update stops the tool it is waiting for", .timeLimit(.minutes(1)))
  func cancelStops() async {
    let running = Task {
      try await ChildProcess.run("/bin/sleep", ["600"], failing: .invalid, pause: ManualClock.never)
    }
    running.cancel()
    await #expect(throws: UpdateFailure.invalid) { try await running.value }
  }

  @Test("a tool that runs past its limit is stopped", .timeLimit(.minutes(1)))
  func limitStops() async {
    await #expect(throws: UpdateFailure.eject) {
      try await ChildProcess.run("/bin/sleep", ["600"], failing: .eject, pause: { _ in })
    }
  }

  @Test("cleanup that must finish runs to its end in a cancelled update")
  func cleanupFinishes() async throws {
    let running = Task {
      try await ChildProcess.run(
        "/bin/sleep",
        ["0.2"],
        failing: .invalid,
        stopsWhenCancelled: false,
        pause: ManualClock.never
      )
    }
    running.cancel()
    try await running.value
  }

  @Test("a tool that can't start fails at once rather than waiting")
  func cantStart() async {
    await #expect(throws: UpdateFailure.save) {
      try await ChildProcess.run("/nonexistent/tool", [], failing: .save, pause: ManualClock.never)
    }
  }
}
