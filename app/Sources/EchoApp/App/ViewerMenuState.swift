import EchoUI

/// What the View menu shows of the open visit: which items apply now, and which are on.
struct ViewerMenuState: Equatable {
  /// Whether a picture shows, so the items apply.
  var connected: Bool
  /// Whether control may be taken.
  var canControl: Bool
  /// Whether the person controls the other Mac now.
  var controlling: Bool
  /// Whether the stats show.
  var showsStats: Bool
  /// Fit or Actual Size.
  var scale: ViewerScale
}
