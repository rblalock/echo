import EchoLink
import EchoWire
import Synchronization

extension Link {
  /// Both ends of a link in memory, for testing a viewer and a shared Mac against each other in one process. The
  /// viewer's end opens file streams, which reach the shared Mac's.
  ///
  /// - Parameters:
  ///   - viewer: The viewer's key, which the shared Mac's end sees as its peer.
  ///   - host: The shared Mac's key, which the viewer's end sees as its peer.
  ///   - cleared: Called when the shared Mac's end is let in, or its request reaches the person.
  ///   - quiet: Called when the viewer's end stops its pings, as a link kept after its session does.
  ///   - reads: Called with the longest body each control receive accepts, on either end.
  /// - Returns: The two ends, and a function that ends every lane and side stream, as a dropped connection would.
  public static func memoryPair(
    viewer: KeyHash,
    host: KeyHash,
    cleared: @escaping @Sendable () -> Void = {},
    quiet: @escaping @Sendable () -> Void = {},
    reads: @escaping @Sendable (Int) -> Void = { _ in }
  ) -> (viewer: Link, host: Link, close: @Sendable () -> Void) {
    let control = LaneStream<ControlMessage>.memoryPair(reads: reads)
    let input = LaneStream<InputMessage>.memoryPair()
    let video = LaneStream<Frame>.memoryPair()
    let ending = Ending()
    let arrivals = SideArrivals()
    let sides = Mutex<[@Sendable () -> Void]>([])
    let close: @Sendable () -> Void = {
      control.close()
      input.close()
      video.close()
      ending.finish()
      for close in sides.withLock({ $0 }) {
        close()
      }
    }
    let opening: @Sendable () async throws(LinkError) -> SideStream<FileMessage> = { () async throws(LinkError) in
      guard !ending.hasEnded else {
        throw .closed
      }
      let (viewer, host, breaks) = SideStream<FileMessage>.memoryPair()
      sides.withLock { $0.append(breaks) }
      if !arrivals.offer(host) {
        await host.end()
      }
      return viewer
    }
    return (
      Link(
        local: viewer,
        peer: host,
        control: control.0,
        input: input.0,
        video: video.0,
        ending: ending,
        opening: opening,
        quiet: quiet
      ),
      Link(
        local: host,
        peer: viewer,
        control: control.1,
        input: input.1,
        video: video.1,
        ending: ending,
        arrivals: arrivals,
        cleared: cleared
      ),
      close
    )
  }
}
