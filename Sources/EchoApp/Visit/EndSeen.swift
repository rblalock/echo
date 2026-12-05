/// When how a transfer or a fetch ended starts its few seconds on the card: at once while the person can read it, else
/// once they can. Letting go by clicking another app is how a copy is brought here, so its end usually comes while the
/// window is behind that app, and would be gone before anyone saw it. A message over the picture, which hides the card,
/// isn't waited for: the end goes with its few seconds under it.
struct EndSeen {
  // Whether an end came while the card couldn't be read, and waits for it.
  private var waiting = false

  /// An end came.
  ///
  /// - Parameter seen: Whether the person can read the card now.
  /// - Returns: Whether its few seconds start now.
  mutating func ended(seen: Bool) -> Bool {
    waiting = !seen
    return seen
  }

  /// The card came into sight, or went out of it.
  ///
  /// - Parameter seen: Whether the person can read it now.
  /// - Returns: Whether an end that waited starts its few seconds now.
  mutating func seenChanged(_ seen: Bool) -> Bool {
    guard seen, waiting else {
      return false
    }
    waiting = false
    return true
  }

  /// Something new took the card, so no end waits.
  mutating func clear() {
    waiting = false
  }
}
