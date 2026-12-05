/// Where the coasting after a flick is: the scroll that keeps going once the fingers lift.
public enum ScrollMomentum: UInt8, Sendable {
  /// Not coasting.
  case none = 0
  /// Coasting began.
  case began = 1
  /// Still coasting.
  case changed = 2
  /// Coasting ended.
  case ended = 3
}
