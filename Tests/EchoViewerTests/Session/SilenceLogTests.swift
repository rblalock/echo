import Testing

@testable import EchoViewer

struct SilenceLogTests {
  @Test(
    "a silence of a quarter second or more is logged as the reply that ends it comes, with the frames since the last"
  )
  func logged() {
    var log = SilenceLog()
    let short = log.replied(after: .seconds(1), at: .milliseconds(1_200), arrived: 3)
    let goingOn = log.checked(lastReply: .milliseconds(1_200), at: .milliseconds(1_500))
    let again = log.checked(lastReply: .milliseconds(1_200), at: .milliseconds(1_750))
    let long = log.replied(after: .milliseconds(1_200), at: .milliseconds(1_600), arrived: 7)
    #expect(short == nil)
    #expect(goingOn == "Silent for 300 ms so far")
    #expect(again == nil)
    #expect(long == "Silent for 400 ms, 4 frames arrived meanwhile; it answered again")
  }
}
