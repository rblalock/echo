import AppKit
import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct CardWindowTests {
  @Test("a card window not placed yet has an empty card at its place, never a null one AppKit refuses as a frame")
  func unplacedCardIsEmpty() {
    let window = CardWindow(content: NSView())
    #expect(!window.card.isNull)
    #expect(window.card.size == .zero)
  }

  @Test("a card put at a place reads back at that place, the room around it and less above it when asked")
  func cardReadsBack() {
    let card = NSRect(x: 100, y: 200, width: 300, height: 180)
    let window = CardWindow(content: NSView(), top: 6)
    window.setCard(card, display: false)
    #expect(window.card == card)
    #expect(window.frame.maxY == card.maxY + 6)
    #expect(window.frame.minX == card.minX - CardLayout.room)
  }

  @Test("a card resized keeps its top edge and its place, with the room around it")
  func cardFitsKeepingItsTop() {
    let window = CardWindow(content: NSView())
    window.setCard(NSRect(x: 100, y: 200, width: 300, height: 180), display: false)
    window.fitCard(NSSize(width: 300, height: 240), over: 0)
    #expect(window.card == NSRect(x: 100, y: 140, width: 300, height: 240))
  }

  @Test("a card put away takes no keyboard, no click and offers nothing to accessibility, and takes them back shown")
  func putAwayTakesNothing() {
    let window = CardWindow(content: NSView())
    window.isPutAway = true
    #expect(!window.canBecomeKey)
    #expect(window.ignoresMouseEvents)
    #expect(window.accessibilityChildren()?.isEmpty == true)
    window.isPutAway = false
    #expect(window.canBecomeKey)
    #expect(!window.ignoresMouseEvents)
  }
}
