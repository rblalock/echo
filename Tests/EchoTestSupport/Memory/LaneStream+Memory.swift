import EchoLink
import EchoWire
import Foundation

extension LaneStream {
  /// Two ends of one lane in memory, for testing the two sides of a session against each other.
  ///
  /// - Parameter reads: Called with the longest body each receive accepts, on either end.
  /// - Returns: The ends, each receiving what the other sends, and a function that ends the lane for both.
  public static func memoryPair(
    reads: @escaping @Sendable (Int) -> Void = { _ in }
  ) -> (LaneStream, LaneStream, close: @Sendable () -> Void) {
    let forward = MemoryPipe()
    let backward = MemoryPipe()
    let close: @Sendable () -> Void = {
      forward.close()
      backward.close()
    }
    return (
      end(sending: forward, receiving: backward, reads: reads),
      end(sending: backward, receiving: forward, reads: reads),
      close
    )
  }

  private static func end(
    sending: MemoryPipe,
    receiving: MemoryPipe,
    reads: @escaping @Sendable (Int) -> Void
  ) -> LaneStream {
    LaneStream(
      send: { (message: Data) async throws(LinkError) in
        try sending.put(message)
      },
      receive: { (longest: Int) async throws(LinkError) -> (kind: UInt8, body: Data) in
        reads(longest)
        let message = try await receiving.take {
          receiving.close()
          sending.close()
        }
        let (length, kind) = try unframe(message.prefix(Framing.headerSize), longest: longest)
        guard message.count == Framing.headerSize + length else {
          throw .garbled
        }
        return (kind, message.dropFirst(Framing.headerSize))
      }
    )
  }
}
