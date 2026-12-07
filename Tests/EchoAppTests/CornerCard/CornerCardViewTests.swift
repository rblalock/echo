import AppKit
import EchoTestSupport
import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct CornerCardViewTests {
  @Test("the card fills its bounds exactly after its frame is set to fractional sizes, and takes no click while empty")
  func resizing() throws {
    let card = CornerCardView()
    let hosted = try #require(card.subviews.first)
    for (width, height) in [(245.0, 36.0), (300, 36), (243.2, 36.4), (298.2, 36.4), (250, 48)] {
      card.frame = CGRect(x: 1120 - width, y: 12, width: width, height: height)
      card.layoutSubtreeIfNeeded()
    }
    #expect(hosted.frame == card.bounds)
    #expect(card.hitTest(CGPoint(x: card.frame.midX, y: card.frame.midY)) == nil)
  }

  @Test("an empty corner hides once its card has faded, so nothing of it takes the pointer, and shows with a card")
  func hidesWhenEmpty() async {
    let (fades, fade) = AsyncStream<Void>.makeStream()
    let corner = CornerCardView { _ in
      for await _ in fades { return }
    }
    #expect(corner.isHidden)
    corner.show(CornerCardState(line: "Echo 1.2.0", mark: .offered), primary: {}, cancel: {})
    #expect(!corner.isHidden)
    corner.show(nil, primary: {}, cancel: {})
    #expect(!corner.isHidden)
    fade.yield()
    await eventually { corner.isHidden }
    corner.show(CornerCardState(line: "Echo 1.2.0", mark: .offered), primary: {}, cancel: {})
    #expect(!corner.isHidden)
    fade.finish()
  }
}
