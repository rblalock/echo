import AppKit
import EchoWire

/// How the viewer's own events become input for the shared Mac: positions as fractions of the picture, keys with
/// exactly their modifiers, scrolls in their own units. Pure, so every rule is tested without events.
nonisolated enum InputMapping {
  /// The Fn key's code: the only key that carries Fn. AppKit also sets Fn on arrows and function keys, and posted
  /// there it sticks.
  static let functionKey: UInt16 = 63
  // The modifier keys' codes, as macOS numbers them.
  private static let leftShift: UInt16 = 56
  private static let rightShift: UInt16 = 60
  private static let leftControl: UInt16 = 59
  private static let rightControl: UInt16 = 62
  private static let leftOption: UInt16 = 58
  private static let rightOption: UInt16 = 61
  private static let leftCommand: UInt16 = 55
  private static let rightCommand: UInt16 = 54
  private static let capsLock: UInt16 = 57
  // Each modifier key by code, with the device-dependent bit that tells its own side held: with both Shifts down,
  // letting go of one is an up, though Shift stays held.
  private static let sides: [UInt16: (modifier: Modifiers, bit: UInt)] = [
    leftShift: (.shift, 0x02), rightShift: (.shift, 0x04), leftControl: (.control, 0x01),
    rightControl: (.control, 0x2000), leftOption: (.option, 0x20), rightOption: (.option, 0x40),
    leftCommand: (.command, 0x08), rightCommand: (.command, 0x10),
  ]
  // The left key of each pair, for a modifier held with neither side's bit.
  private static let lefts: [Modifiers: UInt16] = [
    .shift: leftShift, .control: leftControl, .option: leftOption, .command: leftCommand,
  ]
  private static let toggles: [UInt16: Modifiers] = [capsLock: .capsLock, functionKey: .function]
  // `pressedMouseButtons`' bits for the primary and secondary buttons; any other bit is another button.
  private static let primaryAndSecondary = 0b11
  // macOS numbers up to 32 buttons.
  private static let lastButton = 31

  /// Where the picture is drawn in a view: as large as fits in the other display's shape, centred, as the renderer
  /// draws it; the whole view when the shapes match, as they do in a window.
  ///
  /// - Parameters:
  ///   - shape: The other display's size, in any unit.
  ///   - bounds: The view's bounds.
  /// - Returns: The picture's rectangle in the view.
  static func picture(of shape: CGSize, in bounds: CGRect) -> CGRect {
    guard shape.width > 0, shape.height > 0, bounds.width > 0, bounds.height > 0 else {
      return bounds
    }
    let scale = min(bounds.width / shape.width, bounds.height / shape.height)
    let size = CGSize(width: shape.width * scale, height: shape.height * scale)
    return CGRect(
      x: bounds.midX - size.width / 2,
      y: bounds.midY - size.height / 2,
      width: size.width,
      height: size.height
    )
  }

  /// A point in the picture as a fraction of it, from the top left, kept inside it.
  ///
  /// - Parameters:
  ///   - point: The point, in the view's coordinates with the origin at the bottom left.
  ///   - area: Where the picture is in the view.
  /// - Returns: Across and down, 0 to 65,535.
  static func position(_ point: CGPoint, in area: CGRect) -> (x: UInt16, y: UInt16) {
    guard area.width > 0, area.height > 0 else {
      return (0, 0)
    }
    let x = min(max((point.x - area.minX) / area.width, 0), 1) * Pointer.scale
    let y = min(max(1 - (point.y - area.minY) / area.height, 0), 1) * Pointer.scale
    return (UInt16(x.rounded()), UInt16(y.rounded()))
  }

  /// The pointer moving to `point`, or nil when it is outside the picture and no button is held: a move outside isn't
  /// the shared Mac's, but a drag may leave the picture.
  ///
  /// - Parameters:
  ///   - point: Where the pointer is, in the view's coordinates.
  ///   - bounds: Where the picture is in the view.
  ///   - pressed: `NSEvent.pressedMouseButtons`.
  /// - Returns: The move.
  static func move(to point: CGPoint, in bounds: CGRect, pressed: Int) -> Pointer? {
    let held = buttons(pressed)
    guard bounds.contains(point) || !held.isEmpty else {
      return nil
    }
    let (x, y) = position(point, in: bounds)
    return Pointer(x: x, y: y, buttons: held)
  }

  /// Whether `characters` with `flags` is ⌘V, the paste, whatever the layout and Caps Lock.
  ///
  /// - Parameters:
  ///   - characters: The key's characters with ⌘ applied, which are Latin on layouts such as Georgian or Russian,
  ///     whose letters macOS swaps for Latin ones while ⌘ is held.
  ///   - flags: The modifier flags.
  /// - Returns: Whether it is the paste.
  static func isPaste(_ characters: String?, _ flags: NSEvent.ModifierFlags) -> Bool {
    modifiers(flags)
      .subtracting([.capsLock, .function]) == .command && characters?.lowercased() == "v"
  }

  /// The modifiers held.
  ///
  /// - Parameter flags: The event's modifier flags.
  /// - Returns: The wire's modifiers.
  static func modifiers(_ flags: NSEvent.ModifierFlags) -> Modifiers {
    let pairs: [(NSEvent.ModifierFlags, Modifiers)] = [
      (.shift, .shift), (.control, .control), (.option, .option), (.command, .command), (.capsLock, .capsLock),
      (.function, .function),
    ]
    return pairs.reduce(into: Modifiers()) { result, pair in
      if flags.contains(pair.0) {
        result.insert(pair.1)
      }
    }
  }

  /// A key going down or up, with the modifiers held, and Fn only on the Fn key.
  ///
  /// - Parameters:
  ///   - code: The key's code.
  ///   - down: Whether it went down.
  ///   - flags: The modifier flags.
  /// - Returns: The key.
  static func key(code: UInt16, down: Bool, flags: NSEvent.ModifierFlags) -> Key? {
    var held = modifiers(flags)
    if code != functionKey {
      held.remove(.function)
    }
    return Key(code: code, down: down, modifiers: held)
  }

  /// A modifier key going down or up, from a `flagsChanged` event: by its own side's bit for the four kinds that come
  /// in pairs, by its flag for Caps Lock and Fn.
  ///
  /// - Parameters:
  ///   - code: The key's code.
  ///   - flags: The modifier flags after the change, with their device-dependent bits.
  /// - Returns: The key event, or nil for a code that isn't a modifier key.
  static func modifierKey(code: UInt16, flags: NSEvent.ModifierFlags) -> Key? {
    let down: Bool
    if let side = sides[code] {
      down = flags.rawValue & side.bit != 0
    } else if let toggle = toggles[code] {
      let held = modifiers(flags)
      down = held.contains(toggle)
    } else {
      return nil
    }
    return key(code: code, down: down, flags: flags)
  }

  /// The modifier keys held now, each going down by its own side, for input that starts while they are held: the
  /// other Mac never saw them go down. Not Caps Lock, which a key down would toggle there, nor Fn.
  ///
  /// - Parameter flags: The modifier flags held, with their device-dependent bits; a modifier held with neither
  ///   side's bit goes down as its left key.
  /// - Returns: A key down for each, by code.
  static func held(_ flags: NSEvent.ModifierFlags) -> [Key] {
    let held = modifiers(flags)
    let sided = sides.filter { flags.rawValue & $0.value.bit != 0 }
    let unsided = lefts.filter { modifier, _ in
      held.contains(modifier) && !sided.values.contains { $0.modifier == modifier }
    }
    let codes = Set(sided.keys)
      .union(unsided.values)
    return codes.sorted()
      .compactMap { key(code: $0, down: true, flags: flags) }
  }

  /// The pointer buttons held.
  ///
  /// - Parameter pressed: `NSEvent.pressedMouseButtons`: bit 0 the primary button, bit 1 the secondary, higher bits
  ///   the middle and the rest.
  /// - Returns: The wire's buttons.
  static func buttons(_ pressed: Int) -> PointerButtons {
    var buttons: PointerButtons = []
    if pressed & 1 != 0 {
      buttons.insert(.left)
    }
    if pressed & 2 != 0 {
      buttons.insert(.right)
    }
    if pressed & ~primaryAndSecondary != 0 {
      buttons.insert(.other)
    }
    return buttons
  }

  /// A button's number for the wire.
  ///
  /// - Parameter number: `NSEvent.buttonNumber`.
  /// - Returns: The number, 0 to 31.
  static func button(_ number: Int) -> UInt8 {
    UInt8(min(max(number, 0), lastButton))
  }

  /// A scroll in the wire's units: points from a trackpad or Magic Mouse, lines from a mouse wheel.
  ///
  /// - Parameters:
  ///   - dx: `scrollingDeltaX`.
  ///   - dy: `scrollingDeltaY`.
  ///   - precise: `hasPreciseScrollingDeltas`: points when true, lines otherwise.
  ///   - phase: The gesture's phase.
  ///   - momentum: The coasting's phase.
  /// - Returns: The scroll.
  static func scroll(
    dx: CGFloat,
    dy: CGFloat,
    precise: Bool,
    phase: NSEvent.Phase,
    momentum: NSEvent.Phase
  ) -> Scroll {
    Scroll(
      dx: hundredths(dx),
      dy: hundredths(dy),
      lines: !precise,
      phase: scrollPhase(phase),
      momentum: momentumPhase(momentum)
    )
  }

  private static func hundredths(_ value: CGFloat) -> Int32 {
    let units = value * Scroll.unit
    return Int32(clamping: Int(units.rounded()))
  }

  private static func scrollPhase(_ phase: NSEvent.Phase) -> ScrollPhase {
    if phase.contains(.began) {
      return .began
    }
    if phase.contains(.changed) || phase.contains(.stationary) {
      return .changed
    }
    if phase.contains(.ended) {
      return .ended
    }
    if phase.contains(.cancelled) {
      return .cancelled
    }
    return phase.contains(.mayBegin) ? .mayBegin : .none
  }

  private static func momentumPhase(_ phase: NSEvent.Phase) -> ScrollMomentum {
    if phase.contains(.began) {
      return .began
    }
    if phase.contains(.changed) || phase.contains(.stationary) {
      return .changed
    }
    return phase.contains(.ended) || phase.contains(.cancelled) ? .ended : .none
  }
}
