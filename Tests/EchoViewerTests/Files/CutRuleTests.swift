import EchoLink
import EchoWire
import Testing

@testable import EchoViewer

struct CutRuleTests {
  private static func next(
    _ end: FileEnd,
    resumable: Bool = true,
    resuming: Bool = false,
    sessionEnding: Bool = false
  ) -> CutRule.Next {
    CutRule.next(after: end, resumable: resumable, resuming: resuming, sessionEnding: sessionEnding)
  }

  @Test("a drop the link cut waits for the next session, to be taken up there")
  func cutKept() {
    #expect(Self.next(.cut, sessionEnding: true) == .keep(resuming: true))
  }

  @Test("a drop cut while its session stands is taken up at once there, and a resume cut there ends")
  func cutOnce() {
    #expect(Self.next(.cut) == .resumeNow)
    #expect(Self.next(.cut, resuming: true) == .end(.dropped))
  }

  @Test("a resume the link cut before the other Mac answered waits for the next session, to be taken up there")
  func resumeCut() {
    #expect(Self.next(.dropped, resuming: true, sessionEnding: true) == .keep(resuming: true))
    #expect(Self.next(.notOpened, resuming: true, sessionEnding: true) == .keep(resuming: true))
  }

  @Test("a stream that doesn't open while the session stands ends the transfer so")
  func notOpened() {
    #expect(Self.next(.notOpened, resuming: true) == .end(.notOpened))
  }

  @Test("a drop the other Mac no longer holds, or whose resume met no answer, goes again from the start")
  func notHeld() {
    #expect(Self.next(.refused(.gone), resuming: true) == .sendAgain)
    #expect(Self.next(.dropped, resuming: true) == .sendAgain)
    #expect(Self.next(.refused(.gone), resuming: true, sessionEnding: true) == .keep(resuming: false))
  }

  @Test("a drop the session ended before the other Mac took it waits, and goes from the start then")
  func notTaken() {
    #expect(Self.next(.dropped, sessionEnding: true) == .keep(resuming: false))
    #expect(Self.next(.notOpened, sessionEnding: true) == .keep(resuming: false))
    #expect(Self.next(.dropped) == .end(.dropped))
  }

  @Test("a paste is never kept: cut, it ends as dropped")
  func pasteNeverKept() {
    #expect(Self.next(.cut, resumable: false, sessionEnding: true) == .end(.dropped))
    #expect(Self.next(.dropped, resumable: false, sessionEnding: true) == .end(.dropped))
  }

  @Test("a drop that landed, failed or was refused for any other reason is over")
  func over() {
    let landing = FileLanding(outcome: .saved, name: "a")
    for end in [FileEnd.landed(landing), .failed(.cancelled), .refused(.noRoom)] {
      #expect(Self.next(end, resuming: true, sessionEnding: true) == .end(end))
    }
  }
}
