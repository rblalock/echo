/// How one frame reached the viewer, as the link estimate learns from it.
struct Delivery {
  /// Its size.
  var bytes: Int
  /// Bytes already on their way when it left, which it waited behind: the queue the pacer allows.
  var ahead: Int
  /// Host time from when it left to when its acknowledgement arrived.
  var trip: UInt64
  /// From when it left, on this Mac's clock, to when it arrived, on the viewer's: the clocks differ, so only
  /// differences count, but the way back's jitter isn't in it.
  var delay: UInt64
  /// Viewer time since the previous frame arrived, when this one was already out by then.
  var gap: UInt64?
}
