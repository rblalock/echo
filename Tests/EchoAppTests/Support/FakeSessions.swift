import EchoHost
import Observation

@testable import EchoApp

/// The app's sessions as an update sees them, set by a test.
@MainActor
@Observable
final class FakeSessions {
  /// Whether no session is open.
  var idle = true
  /// Whether the person is at this Mac.
  var present = true
  /// What closing answers.
  var answer = IdleAnswer.closed
  /// How many times Echo was closed, and opened again.
  private(set) var closes = 0
  private(set) var resumes = 0
  @ObservationIgnored var closing: () async -> Void = {}

  /// The gate over these sessions.
  var gate: SessionGate {
    SessionGate(
      isIdle: { self.idle },
      isPresent: { self.present },
      close: {
        self.closes += 1
        await self.closing()
        return self.answer
      },
      resume: { self.resumes += 1 }
    )
  }
}
