import Testing

@testable import EchoApp

@MainActor
struct EndSeenTests {
  @Test("an end starts its few seconds at once where the card is read, and once it can be read otherwise")
  func waitsForTheCardToBeRead() {
    var seen = EndSeen()
    let atOnce = seen.ended(seen: true)
    let againAfterRead = seen.seenChanged(true)
    let unread = seen.ended(seen: false)
    let stillUnread = seen.seenChanged(false)
    let read = seen.seenChanged(true)
    let readAgain = seen.seenChanged(true)
    #expect(atOnce && !againAfterRead)
    #expect(!unread && !stillUnread)
    #expect(read && !readAgain)
  }

  @Test("an end that waited is forgotten once something new takes the card")
  func newWorkClears() {
    var seen = EndSeen()
    _ = seen.ended(seen: false)
    seen.clear()
    let read = seen.seenChanged(true)
    #expect(!read)
  }
}
