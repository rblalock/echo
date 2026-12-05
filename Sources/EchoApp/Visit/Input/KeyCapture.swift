import AppKit
import Carbon.HIToolbox
import EchoLink
import EchoWire

/// While on, every key goes to the shared Mac, the ones macOS would take for itself too (⌘Tab, ⌘Space, Mission
/// Control): an event tap catches keys before macOS acts on them, and symbolic hot key mode pauses macOS's own
/// shortcuts. Both need Accessibility on this Mac. The control shortcut stays this Mac's: it takes control or gives it
/// back.
///
/// It can also catch the control shortcut alone, while watching, so another app's shortcut on the same keys can't take
/// it first and leave control one-way; every other key goes on as usual.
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

  private let isAllowed: () -> Bool
  private let shortcut: () -> ControlShortcut
  private let onKey: (Key, _ isPaste: Bool) -> Void
  private let onToggle: () -> Void
  // Whether every key is caught, or the control shortcut alone.
  private var everything = false
  // The control shortcut's key, from its press here to its key up.
  private var held: UInt16?
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  @unsafe private var hotKeys: UnsafeMutableRawPointer?

  /// Creates the capture, off.
  ///
  /// - Parameters:
  ///   - isAllowed: Whether this Mac lets Echo catch keys now.
  ///   - shortcut: The control shortcut as the person has it now.
  ///   - onKey: Receives each key, and whether it is the ⌘V that pastes.
  ///   - onToggle: Called for the control shortcut, to take control or give it back.
  init(
    isAllowed: @escaping () -> Bool = { AXIsProcessTrusted() },
    shortcut: @escaping () -> ControlShortcut,
    onKey: @escaping (Key, _ isPaste: Bool) -> Void,
    onToggle: @escaping () -> Void
  ) {
    self.isAllowed = isAllowed
    self.shortcut = shortcut
    self.onKey = onKey
    self.onToggle = onToggle
  }

  /// Whether keys are caught now.
  var isCatching: Bool {
    tap != nil
  }

  /// The shortcuts macOS has on now, which the control shortcut can't take; empty when they can't be read.
  static func macOSShortcuts() -> Set<KeyChord> {
    var listed: Unmanaged<CFArray>?
    // Unsafe: the array is written through a pointer to a local that outlives the call, and handed over retained.
    guard unsafe CopySymbolicHotKeys(&listed) == noErr,
      let entries = unsafe listed?.takeRetainedValue() as? [[String: Any]]
    else {
      return []
    }
    let enabled = entries.filter { $0[kHISymbolicHotKeyEnabled as String] as? Bool == true }
    return Set(
      enabled.compactMap { entry in
        guard let code = entry[kHISymbolicHotKeyCode as String] as? Int,
          let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int
        else {
          return nil
        }
        return KeyChord.carbon(code: code, modifiers: modifiers)
      }
    )
  }

  isolated deinit {
    stop()
  }

  /// Starts catching keys, or changes which; without Accessibility, as when it is turned off during a visit, stops.
  ///
  /// - Parameter everything: Whether every key is caught, or the control shortcut alone.
  func start(everything: Bool) {
    guard isAllowed() else {
      stop()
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
          let decision = MainActor.assumeIsolated {
            KeyCapture.decide(
              type,
              event,
              everything: capture.everything,
              shortcut: capture.shortcut(),
              held: &capture.held
            )
          }
          switch decision {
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
    held = nil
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
  ///   - everything: Whether every key is caught, or the control shortcut alone.
  ///   - shortcut: The control shortcut.
  ///   - held: The shortcut's key, from its press here to its key up, kept from one event to the next.
  /// - Returns: Whether to pass it to this Mac, send it to the shared Mac, take or give back control, or swallow it.
  nonisolated static func decide(
    _ type: CGEventType,
    _ event: CGEvent,
    everything: Bool,
    shortcut: ControlShortcut,
    held: inout UInt16?
  ) -> Decision {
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
    // The shortcut goes down once to switch; its repeats and its key up are swallowed, so nothing else sees half of
    // it, even once its modifiers are let go first. A fresh press of its key alone is that key's own.
    if type != .flagsChanged, code == shortcut.keyCode || code == held {
      let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
      let pressed = shortcut.matches(code, InputMapping.modifiers(flags))
      let rest = held == code && (type == .keyUp || repeated)
      held = type == .keyDown && (pressed || rest) ? code : nil
      if pressed || rest {
        return pressed && type == .keyDown && !repeated ? .toggle : .swallow
      }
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
