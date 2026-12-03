import EchoLink
import EchoWire

/// This Mac's input as a session uses it: a seam, live through `CGEvent` and faked in tests.
struct Posting: Sendable {
  /// Posts one message from the viewer, after those before it; never waits.
  var post: @Sendable (InputMessage) -> Void
  /// The picture now shows this display, which positions are fractions of.
  var show: @Sendable (_ display: UInt32) -> Void
  /// Whether Echo may control this Mac.
  var mayControl: @Sendable () -> Bool
  /// What was copied on this Mac since the last look, read only where macOS doesn't ask.
  var copied: @Sendable () async -> ClipboardCopy?
  /// Whether the screen is locked: now, then on every change.
  var locks: AsyncStream<Bool>
  /// Lets go of everything, stops watching, and ends `locks`.
  var finish: @Sendable () async -> Void
}
