import EchoWire

/// What the main window does once it has landed from full screen
/// (``WindowFrames/land(isFullScreen:display:hasVisit:)``).
enum WindowLanding: Equatable {
  /// Nothing more: it is where it went.
  case stay
  /// The display took another shape on the way: the window grows to it as for any new shape.
  case grow(DisplayInfo)
  /// Its visit ended: it goes back to the frame from before the visit, if it has one.
  case goBack
}
