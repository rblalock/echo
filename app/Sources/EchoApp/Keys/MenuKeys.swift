/// The keys of Echo's menus, wherever they show: one place, so a label never says one key and the binding answers
/// another, and the control shortcut never takes one of them.
nonisolated enum MenuKeys {
  static let settings = MenuChord(",")
  static let quit = MenuChord("q")
  static let hide = MenuChord("h")
  static let hideOthers = MenuChord("h", [.option, .command])
  static let copy = MenuChord("c")
  static let paste = MenuChord("v")
  static let selectAll = MenuChord("a")
  static let stats = MenuChord("i")
  static let fit = MenuChord("0")
  static let actualSize = MenuChord("1")
  static let sidebar = MenuChord("s", [.control, .command])
  static let fullScreen = MenuChord("f", [.control, .command])
  static let minimize = MenuChord("m")
  static let close = MenuChord("w")

  /// Every key of Echo's menus.
  static let chords: Set<MenuChord> = [
    settings, quit, hide, hideOthers, copy, paste, selectAll, stats, fit, actualSize, sidebar, fullScreen, minimize,
    close,
  ]
}
