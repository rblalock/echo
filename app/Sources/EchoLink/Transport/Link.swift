import EchoWire

/// One connection between the two Macs: who is on the other end, and its three lanes. The connection lasts as long
/// as its lanes are kept.
public struct Link: Sendable {
  /// This Mac's key.
  public let local: KeyHash
  /// The other Mac's key, as its TLS handshake proved it.
  public let peer: KeyHash
  /// Hello, pairing, displays, the viewport, the stream started, key frame requests, notices, clock probes and the
  /// shared Mac's copied text.
  public let control: LaneStream<ControlMessage>
  /// Keys, pointer, clicks, scroll, let go, the viewer's copied text and frame acknowledgements.
  public let input: LaneStream<InputMessage>
  /// Frames.
  public let video: LaneStream<Frame>
  let ending: Ending

  /// Makes a link of lanes already open: QUIC's, or, in this package's tests, memory's.
  ///
  /// - Parameters:
  ///   - local: This Mac's key.
  ///   - peer: The other Mac's key.
  ///   - control: The control lane.
  ///   - input: The input lane.
  ///   - video: The video lane.
  ///   - ending: Fires when the connection ends.
  package init(
    local: KeyHash,
    peer: KeyHash,
    control: LaneStream<ControlMessage>,
    input: LaneStream<InputMessage>,
    video: LaneStream<Frame>,
    ending: Ending
  ) {
    self.local = local
    self.peer = peer
    self.control = control
    self.input = input
    self.video = video
    self.ending = ending
  }

  /// Returns once the connection has ended, without reading from any lane, or when this task is cancelled.
  ///
  /// A pending receive must never be cancelled on a lane that is still in use: on QUIC that ends the stream. This
  /// is how to notice the other Mac leaving while not reading.
  public func untilClosed() async {
    await ending.wait()
  }
}
