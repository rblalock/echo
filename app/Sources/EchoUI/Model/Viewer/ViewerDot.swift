/// The colour of the dot before the viewer's state.
public enum ViewerDot: Equatable, Sendable {
  /// Watching.
  case green
  /// Controlling.
  case blue
  /// Waiting or reconnecting.
  case orange
  /// Anything else.
  case gray
}
