import CoreVideo

/// Where a viewer's pictures are drawn: a window's Metal layer in the app, or anything else that can show a decoded
/// picture, such as a terminal. Pictures come decoded, as 4:4:4 IOSurface-backed pixel buffers, on the playback
/// actor's queue, one at a time, paced to the display by ``ViewerSession``.
public struct PictureSink: Sendable {
  /// Draws a decoded picture and calls its second argument with the host time it reached the screen, on no
  /// particular thread; returns whether it was drawn, and when not, never calls it.
  public var draw: @Sendable (CVPixelBuffer, @escaping @Sendable (UInt64) -> Void) -> Bool

  /// Creates a sink.
  ///
  /// - Parameter draw: Draws a picture, and says when it reached the screen.
  public init(draw: @escaping @Sendable (CVPixelBuffer, @escaping @Sendable (UInt64) -> Void) -> Bool) {
    self.draw = draw
  }
}
