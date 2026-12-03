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
  /// Says the link no longer waits at the door: it was let in, or its request reached the person.
  let cleared: @Sendable () -> Void
  // Stops the connection's own keep-alive pings, so a connection kept after its session lets itself time out.
  private let quiet: @Sendable () -> Void

  /// Makes a link of lanes already open: QUIC's, or, in this package's tests, memory's.
  ///
  /// - Parameters:
  ///   - local: This Mac's key.
  ///   - peer: The other Mac's key.
  ///   - control: The control lane.
  ///   - input: The input lane.
  ///   - video: The video lane.
  ///   - ending: Fires when the connection ends.
  ///   - cleared: Called once the link is let in, or its request reaches the person: it no longer counts as
  ///     waiting at the door. Nothing for a link the viewer dialled.
  ///   - quiet: Stops the connection's keep-alive pings. Nothing where there are none.
  package init(
    local: KeyHash,
    peer: KeyHash,
    control: LaneStream<ControlMessage>,
    input: LaneStream<InputMessage>,
    video: LaneStream<Frame>,
    ending: Ending,
    cleared: @escaping @Sendable () -> Void = {},
    quiet: @escaping @Sendable () -> Void = {}
  ) {
    self.local = local
    self.peer = peer
    self.control = control
    self.input = input
    self.video = video
    self.ending = ending
    self.cleared = cleared
    self.quiet = quiet
  }

  /// Returns once the connection has ended, without reading from any lane, or when this task is cancelled.
  ///
  /// A pending receive must never be cancelled on a lane that is still in use: on QUIC that ends the stream. This
  /// is how to notice the other Mac leaving while not reading.
  public func untilClosed() async {
    await ending.wait()
  }

  /// The session is over and this copy of the link is about to go. One this Mac ended itself goes as usual, and its
  /// going ends the connection; one the other Mac ended (it said goodbye, quit, crashed or dropped off the network) is
  /// kept and never let go, as ``EndedConnections`` says, with its pings stopped so the connection times out by itself.
  ///
  /// - Parameter endedHere: Whether this Mac ended the session, as the person disconnecting or quitting does.
  /// - Returns: Whether it was kept.
  @discardableResult
  package func letGo(endedHere: Bool) -> Bool {
    guard !endedHere else {
      return false
    }
    quiet()
    EndedConnections.keep(self)
    return true
  }
}
