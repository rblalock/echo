import CoreGraphics
import EchoLink
import EchoWire

/// The `CGEvent` for each input message, built exactly: the modifiers held, the button's own number, scroll in the
/// units macOS's own trackpad and wheel events use, and a tag on every event, so Echo drops what it posted itself.
enum InputEvents {
  // macOS posts trackpad scrolls with 10 points to a line; the line fields carry points over this.
  private static let pointsPerLine = 10.0

  /// A key going down or up, with exactly its modifiers: macOS would otherwise add its own, such as Fn on arrow keys,
  /// and they stick.
  static func key(_ key: Key, repeating: Bool, source: CGEventSource) -> CGEvent? {
    let event = CGEvent(keyboardEventSource: source, virtualKey: key.code, keyDown: key.down)
    event?.flags = flags(key.modifiers)
    event?.setIntegerValueField(.keyboardEventAutorepeat, value: repeating ? 1 : 0)
    return tagged(event)
  }

  /// The pointer moving to `point`, a drag while a button is held.
  static func move(
    to point: CGPoint,
    buttons: PointerButtons,
    modifiers: Modifiers,
    source: CGEventSource
  ) -> CGEvent? {
    let (type, button): (CGEventType, CGMouseButton) =
      if buttons.contains(.left) {
        (.leftMouseDragged, .left)
      } else if buttons.contains(.right) {
        (.rightMouseDragged, .right)
      } else if buttons.contains(.other) {
        (.otherMouseDragged, .center)
      } else {
        (.mouseMoved, .left)
      }
    let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
    event?.flags = flags(modifiers)
    return tagged(event)
  }

  /// A button going down or up at `point`, as its own number, with its click count.
  static func click(_ click: Click, at point: CGPoint, modifiers: Modifiers, source: CGEventSource) -> CGEvent? {
    let (type, button): (CGEventType, CGMouseButton) =
      switch (click.button, click.down) {
      case (0, true): (.leftMouseDown, .left)
      case (0, false): (.leftMouseUp, .left)
      case (1, true): (.rightMouseDown, .right)
      case (1, false): (.rightMouseUp, .right)
      case (_, true): (.otherMouseDown, .center)
      case (_, false): (.otherMouseUp, .center)
      }
    let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
    event?.setIntegerValueField(.mouseEventButtonNumber, value: Int64(click.button))
    event?.setIntegerValueField(.mouseEventClickState, value: Int64(click.count))
    event?.flags = flags(modifiers)
    return tagged(event)
  }

  /// A scroll at `point`: lines for a mouse wheel; points for a trackpad, with the whole points in the wheel fields and
  /// what is left over carried to the next scroll in `remainder`, so slow scrolling isn't rounded away.
  static func scroll(
    _ scroll: Scroll,
    at point: CGPoint,
    modifiers: Modifiers,
    remainder: inout (x: Double, y: Double),
    source: CGEventSource
  ) -> CGEvent? {
    let dx = Double(scroll.dx) / Scroll.unit
    let dy = Double(scroll.dy) / Scroll.unit
    let event: CGEvent?
    if scroll.lines {
      event = CGEvent(
        scrollWheelEvent2Source: source,
        units: .line,
        wheelCount: 2,
        wheel1: Int32(dy.rounded(.towardZero)),
        wheel2: Int32(dx.rounded(.towardZero)),
        wheel3: 0
      )
      event?.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: dy)
      event?.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: dx)
    } else {
      let x = dx + remainder.x
      let y = dy + remainder.y
      let wholeX = x.rounded(.towardZero)
      let wholeY = y.rounded(.towardZero)
      remainder = (x - wholeX, y - wholeY)
      event = CGEvent(
        scrollWheelEvent2Source: source,
        units: .pixel,
        wheelCount: 2,
        wheel1: Int32(wholeY),
        wheel2: Int32(wholeX),
        wheel3: 0
      )
      event?.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(wholeY))
      event?.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(wholeX))
      event?.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: y / pointsPerLine)
      event?.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: x / pointsPerLine)
    }
    event?.location = point
    event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase(scroll.phase))
    event?.setIntegerValueField(.scrollWheelEventMomentumPhase, value: Int64(scroll.momentum.rawValue))
    event?.flags = flags(modifiers)
    return tagged(event)
  }

  /// The event flags for exactly these modifiers.
  static func flags(_ modifiers: Modifiers) -> CGEventFlags {
    var flags: CGEventFlags = []
    if modifiers.contains(.shift) {
      flags.insert(.maskShift)
    }
    if modifiers.contains(.control) {
      flags.insert(.maskControl)
    }
    if modifiers.contains(.option) {
      flags.insert(.maskAlternate)
    }
    if modifiers.contains(.command) {
      flags.insert(.maskCommand)
    }
    if modifiers.contains(.capsLock) {
      flags.insert(.maskAlphaShift)
    }
    if modifiers.contains(.function) {
      flags.insert(.maskSecondaryFn)
    }
    return flags
  }

  // macOS's scroll phases, as `CGEvent` takes them.
  private static func phase(_ phase: ScrollPhase) -> Int64 {
    switch phase {
    case .none: 0
    case .began: 1
    case .changed: 2
    case .ended: 4
    case .cancelled: 8
    case .mayBegin: 128
    }
  }

  private static func tagged(_ event: CGEvent?) -> CGEvent? {
    event?.setIntegerValueField(.eventSourceUserData, value: InputTag.value)
    return event
  }
}
