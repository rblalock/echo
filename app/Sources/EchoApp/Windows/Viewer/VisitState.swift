import EchoUI
import EchoViewer

/// Everything one visit shows and remembers, apart from the window and the session themselves. Each visit starts from
/// a fresh one, so nothing of a visit, such as control or a paused picture, reaches the next.
struct VisitState {
  /// Where the visit has got to.
  var phase = ViewerPhase.connecting
  /// Whether the person watches or controls.
  var mode = ViewerMode.watching
  /// Fit, or one pixel per pixel.
  var scale = ViewerScale.fit
  /// Whether the stats show.
  var showsStats = false
  /// Whether the window can be seen, so a session made by a reconnect draws only while it can.
  var pictureVisible = true
  /// Whether connecting has lasted long enough to say so.
  var connectingShown = false
  /// While a reconnect is under way, the picture it paused and whether the person was controlling: the paused picture
  /// stays until the new session draws a frame, and control comes back with it.
  var paused: (picture: Watching, mode: ViewerMode)?
  /// A note shown for a moment, such as one visit at a time.
  var passingNote: String?
  /// The display the person chose, shown again after a reconnect.
  var chosenDisplay: UInt32?
  /// Whether the person took control in this visit: only then does a copy made there come back here.
  var tookControl = false
  /// The display asked of the other Mac in this connection, so it is asked once, not again with every update.
  var requested: UInt32?
  /// Whether the window is in full screen, as it reports.
  var fullScreen = false
}
