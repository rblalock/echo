import AppKit
import EchoWire
import Observation

/// Settings' recorder for the control shortcut: once asked, the next shortcut typed in Echo is taken, if it can take
/// control, and kept; one that can't is refused with why, and the recorder waits for another. Esc alone, or a second
/// click, stops it.
@Observable
final class ShortcutRecorder {
  /// What a key typed while recording does.
  nonisolated enum Outcome: Equatable, Sendable {
    /// Esc alone: recording stops, the shortcut as it was.
    case stop
    /// A key that types nothing, as a dead key's first press: there is nothing a menu could show, so it waits on.
    case typesNothing
    /// A shortcut that can't take control, and why; it waits on.
    case refused(ControlShortcut, ControlShortcut.Refusal)
    /// A shortcut that can: kept, and recording stops.
    case kept(ControlShortcut)
  }

  /// Whether it waits for a shortcut.
  private(set) var isRecording = false
  /// What the last key typed while it waits did, when it waits on.
  private(set) var last: Outcome?
  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let macOSKeeps: () -> Set<KeyChord>
  @ObservationIgnored private var monitor: Any?

  /// Creates the recorder, stopped.
  ///
  /// - Parameters:
  ///   - preferences: Where the shortcut is kept.
  ///   - macOSKeeps: Reads the shortcuts macOS has on now.
  init(preferences: Preferences, macOSKeeps: @escaping () -> Set<KeyChord>) {
    self.preferences = preferences
    self.macOSKeeps = macOSKeeps
  }

  isolated deinit {
    stop()
  }

  /// What a key typed while recording does.
  ///
  /// - Parameters:
  ///   - keyCode: The key's code.
  ///   - character: The key's character with no modifier applied, if it types one.
  ///   - modifiers: The modifiers held.
  ///   - macOSKeeps: The shortcuts macOS has on now.
  /// - Returns: The outcome.
  nonisolated static func outcome(
    keyCode: UInt16,
    character: String?,
    modifiers: Modifiers,
    macOSKeeps: Set<KeyChord>
  ) -> Outcome {
    if keyCode == KeyCode.escape, modifiers.isDisjoint(with: KeyChord.chordModifiers) {
      return .stop
    }
    guard let character, !character.isEmpty else {
      return .typesNothing
    }
    let shortcut = ControlShortcut(keyCode: keyCode, character: character, modifiers: modifiers)
    if let refusal = shortcut.refusal(macOSKeeps: macOSKeeps) {
      return .refused(shortcut, refusal)
    }
    return .kept(shortcut)
  }

  /// Starts waiting for a shortcut, or stops if it waits.
  func toggle() {
    guard !isRecording else {
      stop()
      return
    }
    isRecording = true
    let keeps = macOSKeeps()
    // Before the menus, so a shortcut one of them answers is refused rather than run.
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      self?.take(event, macOSKeeps: keeps)
      return nil
    }
  }

  /// Gives the control shortcut back to ⌘Esc.
  func reset() {
    stop()
    preferences.controlShortcut = .standard
  }

  /// Stops waiting, as Settings closes or another window takes the keys.
  func stop() {
    if let monitor {
      NSEvent.removeMonitor(monitor)
    }
    monitor = nil
    isRecording = false
    last = nil
  }

  private func take(_ event: NSEvent, macOSKeeps: Set<KeyChord>) {
    let outcome = Self.outcome(
      keyCode: event.keyCode,
      character: event.characters(byApplyingModifiers: []),
      modifiers: Modifiers(event.modifierFlags),
      macOSKeeps: macOSKeeps
    )
    switch outcome {
    case .stop:
      stop()
    case .typesNothing, .refused:
      last = outcome
    case .kept(let shortcut):
      stop()
      preferences.controlShortcut = shortcut
    }
  }
}
