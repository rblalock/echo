import EchoWire
import Network

/// Gathers a connection's session lanes as they arrive, in any order, and holds every one open until the session they
/// make has ended.
actor LaneArrivals {
  private var streams: [Lane: QUIC.Stream<QUICStream>] = [:]
  private var finished = false
  private var waiting: [CheckedContinuation<Void, Never>] = []

  /// Whether all three lanes have arrived.
  var isComplete: Bool {
    streams.count == Lane.session.count
  }

  /// Adds a session lane's stream.
  ///
  /// - Returns: The three lanes once this one completes them; nil before that, for a lane that came twice, or for one
  ///   that came after the connection was given up.
  func add(_ stream: QUIC.Stream<QUICStream>, as lane: Lane)
    -> (LaneStream<ControlMessage>, LaneStream<InputMessage>, LaneStream<Frame>)?
  {
    guard !finished, streams[lane] == nil else {
      return nil
    }
    streams[lane] = stream
    guard let control = streams[.control], let input = streams[.input], let video = streams[.video] else {
      return nil
    }
    return (LaneStream(stream: control), LaneStream(stream: input), LaneStream(stream: video))
  }

  /// Returns once ``finish()`` has been called.
  func untilFinished() async {
    guard !finished else {
      return
    }
    await withCheckedContinuation { waiting.append($0) }
  }

  /// Ends the session: every stream held open is let go.
  func finish() {
    finished = true
    for continuation in waiting {
      continuation.resume()
    }
    waiting.removeAll()
  }
}
