import EchoLink
import EchoWire

extension Link {
  /// Both ends of a link in memory, for testing a viewer and a shared Mac against each other in one process.
  ///
  /// - Parameters:
  ///   - viewer: The viewer's key, which the shared Mac's end sees as its peer.
  ///   - host: The shared Mac's key, which the viewer's end sees as its peer.
  /// - Returns: The two ends, and a function that ends every lane, as a dropped connection would.
  public static func memoryPair(
    viewer: KeyHash,
    host: KeyHash
  ) -> (viewer: Link, host: Link, close: @Sendable () -> Void) {
    let control = LaneStream<ControlMessage>.memoryPair()
    let input = LaneStream<InputMessage>.memoryPair()
    let video = LaneStream<Frame>.memoryPair()
    let ending = Ending()
    let close: @Sendable () -> Void = {
      control.close()
      input.close()
      video.close()
      ending.finish()
    }
    return (
      Link(local: viewer, peer: host, control: control.0, input: input.0, video: video.0, ending: ending),
      Link(local: host, peer: viewer, control: control.1, input: input.1, video: video.1, ending: ending),
      close
    )
  }
}
