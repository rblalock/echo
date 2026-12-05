import EchoWire

/// This Mac's screen as a session uses it: a seam, live through ScreenCaptureKit and faked in tests.
struct Capturing: Sendable {
  /// The displays to tell the viewer about.
  var displays: @Sendable () async throws(HostError) -> Displays
  /// Starts the picture for what the viewer shows, replacing a running one.
  var start: @Sendable (Viewport) async throws(HostError) -> StreamStarted
  /// The viewer received a frame; the time is when its acknowledgement arrived here.
  var acknowledged: @Sendable (FrameAck, UInt64) -> Void
  /// One of this Mac's clock probes came back: its round trip, less the time the viewer held it, its one-way delay
  /// from this Mac's clock to the viewer's, and when, in host time.
  var probed: @Sendable (_ roundTrip: UInt64, _ oneWay: UInt64, _ at: UInt64) -> Void
  /// A frame never left, so the viewer will never acknowledge it.
  var dropped: @Sendable (UInt32) -> Void
  /// The link took a frame only after a wait, at this host time: its own queue is full.
  var blocked: @Sendable (_ at: UInt64) -> Void
  /// Side bytes left on the link beside the frames, at this host time, which the picture counts in what it delivers.
  var sideSent: @Sendable (_ bytes: Int, _ at: UInt64) -> Void
  /// The next frame of this stream decodes alone.
  var keyFrame: @Sendable (_ generation: UInt32) -> Void
  /// Stops the picture and ends `frames` and `notices`.
  var finish: @Sendable () async -> Void
  /// Encoded frames, in order.
  var frames: AsyncStream<EncodedFrame>
  /// Problems with the picture after it started, such as macOS stopping it.
  var notices: AsyncStream<Notice>
  /// One element whenever the displays change, so the viewer is told again.
  var displayChanges: AsyncStream<Void>
  /// Keeps the running picture for the same viewer's next session, these streams ending and nothing encoded until that
  /// session says what it shows; nil where it can't be kept, so each session starts its own.
  var keep: (@Sendable () async -> Kept)? = nil
}
