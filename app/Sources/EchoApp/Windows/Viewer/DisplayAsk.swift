import EchoWire

/// What the visit asks of the window for the display it shows, after the visit's rules.
struct DisplayAsk: Equatable {
  /// The display to show.
  var display: DisplayInfo
  /// Whether the size is sent again even when the window's is unchanged, as a new session needs.
  var newSession: Bool
  /// Whether one pixel per pixel is shown again for it.
  var actualSize: Bool
}
