/// What stops this Mac's picture.
enum HostError: Error, Equatable {
  /// Echo may not record the screen.
  case screenRecordingOff
  /// The display, converter or encoder couldn't start.
  case captureFailed
}
