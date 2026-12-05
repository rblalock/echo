/// Whether the window the picture is in has the person, so input may go through it: key, on the Space on screen, with
/// this Mac at its screen. macOS may keep the window key while another Space is on screen, and make it key again before
/// its Space is, so being key alone is not enough.
struct WindowFocus: Equatable {
  /// Whether the window is key.
  let isKey: Bool
  /// Whether the window's Space is the one on screen.
  let isOnActiveSpace: Bool
  /// Whether this Mac is locked, asleep or switched to another user (``Away``).
  let isAway: Bool

  /// Whether input may go through the window.
  var hasPerson: Bool {
    isKey && isOnActiveSpace && !isAway
  }
}
