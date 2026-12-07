import AppKit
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
}
