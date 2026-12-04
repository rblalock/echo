import EchoLink
import EchoWire
import Testing

@testable import EchoViewer

struct PasteHoldTests {
  private static let onClipboard = FileEnd.landed(FileLanding(outcome: .onClipboard, name: "Picture.png"))

  @Test("a paste that lands in time is followed by its key")
  func inTime() {
    var hold = PasteHold()
    #expect(hold.isHolding)
    #expect(hold.ended(Self.onClipboard) == .paste)
    #expect(!hold.isHolding && !hold.isLate)
    #expect(hold.ranOut() == nil)
  }

  @Test("a paste that lands late isn't, and what lands later is pasted only from there")
  func late() {
    var hold = PasteHold()
    #expect(hold.ranOut() == .late)
    #expect(hold.ended(Self.onClipboard) == nil)
    #expect(hold.isLate)
  }

  @Test("a paste that doesn't reach the clipboard lets the input go without its key")
  func missed() {
    var failed = PasteHold()
    #expect(failed.ended(.failed(.cancelled)) == .missed)
    var refused = PasteHold()
    #expect(refused.ended(.refused(.noRoom)) == .missed)
    var elsewhere = PasteHold()
    #expect(elsewhere.ended(.landed(FileLanding(outcome: .saved, name: "a"))) == .missed)
  }

  @Test("a paste that never landed goes again with the next ⌘V, late too, unless it could only fail again")
  func goesAgain() {
    var dropped = PasteHold()
    _ = dropped.ended(.dropped)
    #expect(dropped.goesAgain)
    var lateThenCancelled = PasteHold()
    _ = lateThenCancelled.ranOut()
    #expect(lateThenCancelled.ended(.failed(.cancelled)) == nil)
    #expect(lateThenCancelled.goesAgain)
    var landed = PasteHold()
    _ = landed.ended(Self.onClipboard)
    #expect(!landed.goesAgain)
    var tooBig = PasteHold()
    _ = tooBig.ended(.refused(.noRoom))
    #expect(!tooBig.goesAgain)
    var unreadable = PasteHold()
    _ = unreadable.ended(.failed(.couldntRead))
    #expect(!unreadable.goesAgain)
  }
}
