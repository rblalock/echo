import CoreGraphics
import EchoWire
import Testing

@testable import EchoViewer

struct DragOutTests {
  private static let picture = CGRect(x: 100, y: 100, width: 400, height: 300)

  @Test("a press counts as carried out only once the pointer is past the picture's edge by the margin")
  func hasLeft() {
    #expect(!DragOut.hasLeft(CGPoint(x: 300, y: 250), picture: Self.picture))
    #expect(!DragOut.hasLeft(CGPoint(x: 100 - DragOut.margin, y: 250), picture: Self.picture))
    #expect(DragOut.hasLeft(CGPoint(x: 99 - DragOut.margin, y: 250), picture: Self.picture))
    #expect(DragOut.hasLeft(CGPoint(x: 300, y: 401 + DragOut.margin), picture: Self.picture))
  }

  @Test("every end lets the button go there: on the picture where it was let go, elsewhere after Escape, at the top")
  func everyEndLetsGo() throws {
    let dropped = DragOut.messages(for: .onPicture(x: 10, y: 20))
    #expect(dropped.last == .click(try #require(Click(button: Click.primary, down: false, count: 1, x: 10, y: 20))))
    #expect(!dropped.contains { if case .key = $0 { true } else { false } })
    let cancelled = DragOut.messages(for: .elsewhere)
    #expect(
      cancelled.prefix(2) == [
        .key(try #require(Key(code: 53, down: true, modifiers: []))),
        .key(try #require(Key(code: 53, down: false, modifiers: []))),
      ]
    )
    guard case .click(let up) = cancelled.last else {
      Issue.record("the button wasn't let go")
      return
    }
    #expect(!up.down && up.button == Click.primary && up.y == 0)
  }
}
