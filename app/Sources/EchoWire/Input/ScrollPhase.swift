/// Where a trackpad scroll is in its gesture, so the shared Mac's apps see it begin, move and end.
public enum ScrollPhase: UInt8, Sendable {
  /// A mouse wheel: no gesture.
  case none = 0
  /// The fingers touched.
  case began = 1
  /// The fingers moved.
  case changed = 2
  /// The fingers lifted.
  case ended = 3
  /// The gesture was cancelled.
  case cancelled = 4
  /// The fingers rest, and may begin to scroll.
  case mayBegin = 5
}
