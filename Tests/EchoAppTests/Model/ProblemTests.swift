import EchoLink
import Testing

@testable import EchoApp

@MainActor
struct ProblemTests {
  @Test("Setup and Settings say each problem in the sentence they said before it had a kind")
  func sentences() {
    #expect(Problem.link(.cantListen).description == LinkError.cantListen.description)
    #expect(Problem.link(.pairedMacsUnreadable).description == LinkError.pairedMacsUnreadable.description)
    #expect(Problem.reopenFailed.description == MenuWords.reopenFailed)
    #expect(Problem.pairAgain.description == LinkError.keyMoved.description)
  }
}
