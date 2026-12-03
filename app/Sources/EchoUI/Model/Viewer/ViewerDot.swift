/// What the dot before the viewer's state says, coloured as the palette colours that meaning.
public enum ViewerDot: Equatable, Sendable {
  /// Watching.
  case live
  /// Controlling.
  case acting
  /// Waiting or reconnecting.
  case waiting
  /// Anything else.
  case resting
}
