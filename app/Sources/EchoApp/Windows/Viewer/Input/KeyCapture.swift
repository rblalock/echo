import AppKit
import Carbon.HIToolbox
import EchoLink
import EchoWire

/// While on, every key goes to the shared Mac, the ones macOS would take for itself too (⌘Tab, ⌘Space, Mission
/// Control): an event tap catches keys before macOS acts on them, and symbolic hot key mode pauses macOS's own
/// shortcuts. Both need Accessibility on this Mac. ⌘Esc stays this Mac's: it gives control back.
@MainActor
@safe
final class KeyCapture {
  // Esc, by key code.
  private nonisolated static let escape: UInt16 = 53

  private let onKey: (Key, _ isPaste: Bool) -> Void
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  @unsafe private var hotKeys: UnsafeMutableRawPointer?

  /// Creates the capture, off.
  ///
  /// - Parameter onKey: Receives each key, and whether it is the ⌘V that pastes.
  init(onKey: @escaping (Key, _ isPaste: Bool) -> Void) {
    self.onKey = onKey
  }

  /// Whether this Mac lets Echo catch keys.
  static var isAllowed: Bool {
    AXIsProcessTrusted()
  }

  isolated deinit {
    stop()
  }

  /// Whether a key with `flags` is ⌘Esc, which gives control back, with Caps Lock on or off.
  ///
  /// - Parameters:
  ///   - code: The key's code.
  ///   - flags: The modifier flags.
  /// - Returns: Whether it is ⌘Esc.
  nonisolated static func isTakeBack(_ code: UInt16, _ flags: NSEvent.ModifierFlags) -> Bool {
    code == escape
      && InputMapping.modifiers(flags)
        .subtracting([.capsLock, .function]) == .command
  }

  /// Starts catching keys; does nothing without Accessibility.
  func start() {
    guard tap == nil, Self.isAllowed else {
      return
    }
    let mask = [CGEventType.keyDown, .keyUp, .flagsChanged]
      .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    // Unsafe: the tap is handed this object without retaining it; `stop()` removes the tap before the object goes.
    let me = unsafe Unmanaged.passUnretained(self)
      .toOpaque()
    guard
      let tap = unsafe CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: mask,
        callback: { _, type, event, info in
          // The tap is on the main run loop, so this runs on the main thread.
          guard let info = unsafe info else {
            return unsafe Unmanaged.passUnretained(event)
          }
          let capture = unsafe Unmanaged<KeyCapture>.fromOpaque(info)
            .takeUnretainedValue()
          switch KeyCapture.decide(type, event) {
          case .pass:
            return unsafe Unmanaged.passUnretained(event)
          case .resume:
            MainActor.assumeIsolated { capture.resume() }
            return unsafe Unmanaged.passUnretained(event)
          case .send(let key, let isPaste):
            MainActor.assumeIsolated { capture.onKey(key, isPaste) }
            return nil
          case .swallow:
            return nil
          }
        },
        userInfo: me
      )
    else {
      return
    }
    let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    self.tap = tap
    self.source = source
    unsafe hotKeys = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled))
  }

  /// Stops catching keys and gives macOS its shortcuts back.
  func stop() {
    if let hotKeys = unsafe hotKeys {
      unsafe PopSymbolicHotKeyMode(hotKeys)
    }
    unsafe hotKeys = nil
    if let tap {
      CGEvent.tapEnable(tap: tap, enable: false)
      CFMachPortInvalidate(tap)
    }
    if let source {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
    }
    tap = nil
    source = nil
  }

  enum Decision: Equatable {
    case pass
    case resume
    case send(Key, isPaste: Bool)
    case swallow
  }

  // macOS turns a slow tap off; it is turned back on rather than lose the keys.
  private func resume() {
    if let tap {
      CGEvent.tapEnable(tap: tap, enable: true)
    }
  }

  /// What to do with a key event the tap caught.
  ///
  /// - Parameters:
  ///   - type: Its type.
  ///   - event: The event.
  /// - Returns: Whether to pass it to this Mac, send it to the shared Mac, or swallow it.
  nonisolated static func decide(_ type: CGEventType, _ event: CGEvent) -> Decision {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
      return .resume
    case .keyDown, .keyUp, .flagsChanged:
      break
    default:
      return .pass
    }
    // Echo's own posts, as when this Mac shares and views itself, are never caught again.
    guard event.getIntegerValueField(.eventSourceUserData) != InputTag.value else {
      return .pass
    }
    // Keys meant for another app's panel, such as Spotlight opened from its menu bar icon, go to it.
    let target = event.getIntegerValueField(.eventTargetUnixProcessID)
    guard target == 0 || target == Int64(getpid()) else {
      return .pass
    }
    let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
    let flags = NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue))
    if isTakeBack(code, flags) {
      return .pass
    }
    // Characters are read only for a key down with ⌘, the only kind that can be the paste.
    let typed = type == .keyDown && flags.contains(.command) ? NSEvent(cgEvent: event) : nil
    let isPaste = InputMapping.isPaste(typed?.characters(byApplyingModifiers: .command), flags)
    let key =
      type == .flagsChanged
      ? InputMapping.modifierKey(code: code, flags: flags)
      : InputMapping.key(code: code, down: type == .keyDown, flags: flags)
    return key.map { .send($0, isPaste: isPaste) } ?? .swallow
  }
}
