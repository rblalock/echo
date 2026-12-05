/// A visit as the control hint sees it: which visit, how many clicks or keys on its picture while watching, whether the
/// person watches, and whether its picture has the screen, where the header that would say so is away.
struct HintMoment: Equatable {
  /// Which visit it is.
  let visit: Int
  /// Bumped by a click or a key on the picture while watching.
  let pulse: Int
  /// Whether the person watches rather than controls.
  let watching: Bool
  /// Whether the visit's picture has the screen, the window landed in full screen.
  let hasScreen: Bool

  /// Whether the hint plays again from `before` to this moment: as the picture takes the screen while watching, and
  /// while it has it, on a click or a key while watching and as control is given back. A visit's first picture plays
  /// it by itself.
  ///
  /// - Parameter before: The moment before, if any.
  /// - Returns: Whether it plays again.
  func replaysHint(after before: HintMoment?) -> Bool {
    guard hasScreen, watching, let before, before.visit == visit else {
      return false
    }
    return !before.hasScreen || !before.watching || pulse != before.pulse
  }
}
