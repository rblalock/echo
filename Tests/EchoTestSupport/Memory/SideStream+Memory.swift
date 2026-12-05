import EchoLink
import EchoWire
import Foundation

extension SideStream {
  /// Two ends of one side stream in memory: the opener's, then the other Mac's.
  ///
  /// - Returns: The ends, each receiving what the other sends, and a function that breaks the stream for both, as a
  ///   dropped connection would.
  public static func memoryPair() -> (SideStream, SideStream, close: @Sendable () -> Void) {
    let forward = MemoryPipe()
    let backward = MemoryPipe()
    let close: @Sendable () -> Void = {
      forward.close()
      backward.close()
    }
    return (
      end(sending: forward, receiving: backward),
      end(sending: backward, receiving: forward),
      close
    )
  }

  // Ending lets the stream go: the other end can no longer send into it, as a QUIC stream let go is reset.
  private static func end(sending: MemoryPipe, receiving: MemoryPipe) -> SideStream {
    SideStream(
      send: { (message: Data) async throws(LinkError) in
        try sending.put(message)
      },
      receive: { (longest: Int) async throws(LinkError) -> (kind: UInt8, body: Data)? in
        let next = try await receiving.next {
          receiving.close()
          sending.close()
        }
        guard let message = next else {
          return nil
        }
        let (length, kind) = try LaneStream<Message>.unframe(message.prefix(Framing.headerSize), longest: longest)
        guard message.count == Framing.headerSize + length else {
          throw .garbled
        }
        return (kind, message.dropFirst(Framing.headerSize))
      },
      finish: { () async throws(LinkError) in
        sending.finish()
      },
      end: {
        sending.finish()
        receiving.close()
      }
    )
  }
}
