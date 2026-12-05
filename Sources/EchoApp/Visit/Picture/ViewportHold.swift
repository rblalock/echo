/// Why the picture's viewport waits: each is held and let go on its own, so one ending never lets go of another.
enum ViewportHold: Hashable {
  /// The person is resizing the window.
  case resizing
  /// The window is entering or leaving full screen.
  case fullScreen
  /// The window moves to fit its picture, to a new shape or to its frame after full screen, whose size was told before
  /// it set off.
  case fitting
}
