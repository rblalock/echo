import AppKit
import EchoUI
import EchoWire

/// Where the person's input goes while a visit shows: to the other Mac only while controlling with the window key and
/// on the Space on screen, the picture uncovered and this Mac at its screen; keys through the tap when system shortcuts
/// are on, and the key ups AppKit holds back while ⌘ is down. The modifier keys held as control starts go first, as
/// the other Mac never saw them go down, and anything held is let go when it stops.
final class PaneInput {
  private let picture: PictureView
  private let preferences: Preferences
  private let onToggle: () -> Void
  private var input: ViewerInput?
  private var chrome: ViewerChromeState?
  private var covered = false
  private var keyUps: Any?
  // This Mac locked, asleep or switched to another user counts as the window not being key.
  private lazy var away = AwayWatch { [weak self] in
    self?.route()
  }
  // Another Space on screen counts as the window not being key, as macOS can keep it key meanwhile.
  private lazy var spaces = SpaceWatch { [weak self] in
    self?.route()
  }
  private lazy var keys = KeyCapture { [preferences] in
    preferences.controlShortcut
  } onKey: { [weak self] key, isPaste in
    self?.caught(key, isPaste: isPaste)
  } onToggle: { [weak self] in
    self?.onToggle()
  }

  /// The window the picture is in, asked whether it is key.
  weak var window: NSWindow?
  /// Called as control starts or stops reaching the other Mac.
  var controlChanged: () -> Void = {}
  /// Whether input goes to the other Mac now (``InputRoute/isControlling(_:_:covered:)``).
  private(set) var controlling = false

  /// Creates the routing for `picture`.
  ///
  /// - Parameters:
  ///   - picture: The view the person's pointer, clicks, scrolls and keys are taken from.
  ///   - preferences: Whether system shortcuts go to the other Mac, and the control shortcut.
  ///   - onToggle: Called on the control shortcut, which takes control or gives it back.
  init(picture: PictureView, preferences: Preferences, onToggle: @escaping () -> Void) {
    self.picture = picture
    self.preferences = preferences
    self.onToggle = onToggle
    picture.shortcut = { [preferences] in preferences.controlShortcut }
    picture.onToggle = onToggle
  }

  /// A key the tap caught, sent only while control reaches the other Mac: the tap can outlast control for a moment,
  /// as when Accessibility is turned off or the window stops being key.
  ///
  /// - Parameters:
  ///   - key: The key.
  ///   - isPaste: Whether it is the ⌘V that pastes.
  func caught(_ key: Key, isPaste: Bool) {
    guard controlling, let input else {
      return
    }
    if isPaste {
      input.paste(key)
    } else {
      input.input(.key(key))
    }
  }

  /// A visit began: its input goes through `input`, and whether this Mac is at its screen is followed.
  ///
  /// - Parameter input: Where the visit's input goes.
  func begin(_ input: ViewerInput) {
    self.input = input
    picture.input = input
    chrome = nil
    covered = false
    stopInput()
    let wasControlling = controlling
    controlling = false
    away.start()
    spaces.start()
    if wasControlling {
      controlChanged()
    }
  }

  /// The visit ended: nothing goes to the other Mac, nothing of the visit is kept that could route input again, and
  /// nothing is followed any more.
  func end() {
    stopInput()
    keys.stop()
    away.stop()
    spaces.stop()
    let wasControlling = controlling
    controlling = false
    chrome = nil
    input = nil
    picture.input = nil
    if wasControlling {
      controlChanged()
    }
  }

  /// Routes input as the visit shows now.
  ///
  /// - Parameters:
  ///   - chrome: What the visit shows.
  ///   - covered: Whether the sidebar or the switch prompt is over the picture, or the window is changing Space.
  func route(_ chrome: ViewerChromeState, covered: Bool) {
    self.chrome = chrome
    self.covered = covered
    route()
  }

  /// Routes input again, as the window became key or stopped being key, or another Space came on screen. Without a
  /// visit nothing goes and nothing is caught.
  func route() {
    let wanted = InputRoute.isControlling(focus, chrome, covered: covered)
    defer { catchKeys() }
    guard wanted != controlling else {
      return
    }
    controlling = wanted
    if wanted, let input {
      window?.makeFirstResponder(picture)
      picture.isTakingInput = true
      input.arrive()
      let flags = CGEventSource.flagsState(.combinedSessionState)
      for key in InputMapping.held(NSEvent.ModifierFlags(rawValue: UInt(flags.rawValue))) {
        input.input(.key(key))
      }
      keyUps = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
        guard let self, let window = self.window, event.window === window, event.modifierFlags.contains(.command)
        else {
          return event
        }
        self.picture.keyUpWithCommand(event)
        return nil
      }
    } else {
      stopInput()
      letGo()
    }
    controlChanged()
  }

  // Changing what the tap catches keeps the tap; it goes only when nothing is caught, or the visit ends.
  private func catchKeys() {
    switch InputRoute.caught(focus, chrome, systemShortcuts: preferences.systemShortcuts, covered: covered) {
    case .everything:
      keys.start(everything: true)
    case .toggle:
      keys.start(everything: false)
    case .nothing:
      keys.stop()
    }
  }

  // The window's focus as AppKit and this Mac have it now.
  private var focus: WindowFocus {
    WindowFocus(
      isKey: window?.isKeyWindow == true,
      isOnActiveSpace: window?.isOnActiveSpace == true,
      isAway: away.isAway
    )
  }

  private func stopInput() {
    picture.isTakingInput = false
    if let keyUps {
      NSEvent.removeMonitor(keyUps)
    }
    keyUps = nil
  }

  // Lets go of anything held on the other Mac.
  private func letGo() {
    input?.input(.letGo(LetGo()))
  }
}
