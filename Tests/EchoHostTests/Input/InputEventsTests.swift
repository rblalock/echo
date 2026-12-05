import CoreGraphics
import EchoLink
import EchoWire
import Testing

@testable import EchoHost

struct InputEventsTests {
  private let point = CGPoint(x: 100, y: 200)

  private func source() throws -> CGEventSource {
    try #require(CGEventSource(stateID: .privateState))
  }

  @Test("a trackpad scroll goes in points, with its line fields a tenth of them, as macOS's own trackpad sends")
  func trackpadScroll() throws {
    var remainder = (x: 0.0, y: 0.0)
    let scroll = Scroll(dx: 0, dy: 2_600, lines: false, phase: .changed, momentum: .none)
    let event = try #require(
      InputEvents.scroll(scroll, at: point, modifiers: [], remainder: &remainder, source: try source())
    )
    #expect(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 26)
    #expect(abs(event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) - 2.6) < 0.001)
    #expect(event.getIntegerValueField(.scrollWheelEventIsContinuous) == 1)
    #expect(event.getIntegerValueField(.scrollWheelEventScrollPhase) == 2)
  }

  @Test("coasting after a flick stays a trackpad scroll, not lines")
  func momentum() throws {
    var remainder = (x: 0.0, y: 0.0)
    let scroll = Scroll(dx: 0, dy: 500, lines: false, phase: .none, momentum: .changed)
    let event = try #require(
      InputEvents.scroll(scroll, at: point, modifiers: [], remainder: &remainder, source: try source())
    )
    #expect(event.getIntegerValueField(.scrollWheelEventIsContinuous) == 1)
    #expect(event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 2)
  }

  @Test("fractions of a point are carried to the next scroll, so slow scrolling isn't rounded away")
  func remainder() throws {
    var remainder = (x: 0.0, y: 0.0)
    let small = Scroll(dx: 0, dy: 40, lines: false, phase: .changed, momentum: .none)
    let first = try #require(
      InputEvents.scroll(small, at: point, modifiers: [], remainder: &remainder, source: try source())
    )
    let second = try #require(
      InputEvents.scroll(small, at: point, modifiers: [], remainder: &remainder, source: try source())
    )
    let third = try #require(
      InputEvents.scroll(small, at: point, modifiers: [], remainder: &remainder, source: try source())
    )
    #expect(first.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 0)
    #expect(second.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 0)
    #expect(third.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 1)
  }

  @Test("a mouse wheel notch goes as one line")
  func wheel() throws {
    var remainder = (x: 0.0, y: 0.0)
    let scroll = Scroll(dx: 0, dy: -100, lines: true, phase: .none, momentum: .none)
    let event = try #require(
      InputEvents.scroll(scroll, at: point, modifiers: [], remainder: &remainder, source: try source())
    )
    #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis1) == -1)
    #expect(event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0)
  }

  @Test("a click carries the keys held, its own button number, and its click count")
  func click() throws {
    let middle = try #require(Click(button: 2, down: true, count: 2, x: 0, y: 0))
    let event = try #require(InputEvents.click(middle, at: point, modifiers: .command, source: try source()))
    #expect(event.type == .otherMouseDown)
    #expect(event.getIntegerValueField(.mouseEventButtonNumber) == 2)
    #expect(event.getIntegerValueField(.mouseEventClickState) == 2)
    #expect(event.flags.contains(.maskCommand))
    let back = try #require(Click(button: 3, down: true, count: 1, x: 0, y: 0))
    let backEvent = try #require(InputEvents.click(back, at: point, modifiers: [], source: try source()))
    #expect(backEvent.getIntegerValueField(.mouseEventButtonNumber) == 3)
  }

  @Test("a middle-button drag goes as the middle button")
  func middleDrag() throws {
    let event = try #require(InputEvents.move(to: point, buttons: .other, modifiers: [], source: try source()))
    #expect(event.type == .otherMouseDragged)
    #expect(event.getIntegerValueField(.mouseEventButtonNumber) == 2)
  }

  @Test("a key goes with exactly its modifiers, marked as a repeat when held, and every event is tagged")
  func key() throws {
    let key = try #require(Key(code: 123, down: true, modifiers: .shift))
    let event = try #require(InputEvents.key(key, repeating: true, source: try source()))
    #expect(event.flags.intersection([.maskShift, .maskSecondaryFn, .maskCommand]) == .maskShift)
    #expect(event.getIntegerValueField(.keyboardEventAutorepeat) == 1)
    #expect(event.getIntegerValueField(.eventSourceUserData) == InputTag.value)
  }
}
