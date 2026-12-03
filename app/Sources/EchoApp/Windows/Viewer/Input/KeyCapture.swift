import AppKit
import Carbon.HIToolbox
import EchoLink
import EchoWire

/// While on, every key goes to the shared Mac, the ones macOS would take for itself too (⌘Tab, ⌘Space, Mission
/// Control): an event tap catches keys before macOS acts on them, and symbolic hot key mode pauses macOS's own
/// shortcuts. Both need Accessibility on this Mac. ⌘Esc stays this Mac's: it takes control or gives it back.
///
/// It can also catch ⌘Esc alone, while watching, so another app's shortcut on the same keys can't take it first and
/// leave control one-way; every other key goes on as usual.
@MainActor
@safe
final class KeyCapture {
  /// What to do with a key event the tap caught.
  enum Decision: Equatable {
    /// Leave it to this Mac.
    case pass
    /// Turn the tap back on.
    case resume
    /// Send it to the shared Mac.
    case send(Key, isPaste: Bool)
    /// Take control or give it back.
    case toggle
    /// Drop it.
    case swallow
  }

  // Esc, by key code.
  private nonisolated static let escape: UInt16 = 53

  private let onKey: (Key, _ isPaste: Bool) -> Void
  private let onToggle: () -> Void
  // Whether every key is caught, or ⌘Esc alone.
  private var everything = false
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  @unsafe private var hotKeys: UnsafeMutableRawPointer?

  /// Creates the capture, off.
  ///
  /// - Parameters:
  ///   - onKey: Receives each key, and whether it is the ⌘V that pastes.
  ///   - onToggle: Called for ⌘Esc, to take control or give it back.
  init(onKey: @escaping (Key, _ isPaste: Bool) -> Void, onToggle: @escaping () -> Void) {
    self.onKey = onKey
    self.onToggle = onToggle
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

  /// Starts catching keys, or changes which; does nothing without Accessibility.
  ///
  /// - Parameter everything: Whether every key is caught, or ⌘Esc alone.
  func start(everything: Bool) {
    guard Self.isAllowed else {
      return
    }
    if tap == nil {
      addTap()
    }
    guard tap != nil else {
      return
    }
    self.everything = everything
    // macOS's own shortcuts are paused only while every key goes to the shared Mac.
    if everything, unsafe hotKeys == nil {
      unsafe hotKeys = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled))
    } else if !everything, let hotKeys = unsafe hotKeys {
      unsafe PopSymbolicHotKeyMode(hotKeys)
      unsafe self.hotKeys = nil
    }
  }

  private func addTap() {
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
          let everything = MainActor.assumeIsolated { capture.everything }
          switch KeyCapture.decide(type, event, everything: everything) {
          case .pass:
            return unsafe Unmanaged.passUnretained(event)
          case .resume:
            MainActor.assumeIsolated { capture.resume() }
            return unsafe Unmanaged.passUnretained(event)
          case .send(let key, let isPaste):
            MainActor.assumeIsolated { capture.onKey(key, isPaste) }
            return nil
          case .toggle:
            // Unstructured: the switch runs once the tap has returned, as it changes what the tap catches.
            Task { @MainActor in capture.onToggle() }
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
  ///   - everything: Whether every key is caught, or ⌘Esc alone.
  /// - Returns: Whether to pass it to this Mac, send it to the shared Mac, take or give back control, or swallow it.
  nonisolated static func decide(_ type: CGEventType, _ event: CGEvent, everything: Bool) -> Decision {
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
    // ⌘Esc goes down once to switch; its repeats and its key up are swallowed, so nothing else sees half of it.
    if type != .flagsChanged, isTakeBack(code, flags) {
      let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
      return type == .keyDown && !repeated ? .toggle : .swallow
    }
    guard everything else {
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
