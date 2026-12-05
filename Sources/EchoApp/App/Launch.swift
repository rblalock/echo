/// What opens as Echo starts.
enum Launch: Equatable {
  /// Nothing but the menu bar item.
  case menuBarOnly
  /// Setup, alone, until it is done.
  case setup
  /// The window a guide cut short by Quit & Reopen came from.
  case guide
  /// The main window.
  case window

  /// What opens: the guide's window when a reopened copy picks a guide up; Setup while it isn't done, as at every
  /// launch before; nothing at login; else the main window.
  ///
  /// - Parameters:
  ///   - atLogin: Whether macOS opened Echo as the person logged in.
  ///   - setupDone: Whether Setup was finished.
  ///   - resumesGuide: Whether a guide cut short by Quit & Reopen picks up now.
  /// - Returns: What opens.
  static func opening(atLogin: Bool, setupDone: Bool, resumesGuide: Bool) -> Launch {
    if resumesGuide {
      return .guide
    }
    if !setupDone {
      return .setup
    }
    return atLogin ? .menuBarOnly : .window
  }
}
