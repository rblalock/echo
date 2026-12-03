import EchoWire
import Foundation
import Network

extension LaneStream {
  /// A lane on a QUIC stream past its lane byte: a header, then exactly its body.
  init(stream: QUIC.Stream<QUICStream>) {
    self.init(
      send: { (message: Data) async throws(LinkError) in
        try await ShieldedSend.send(message, on: stream)
      },
      receive: { (longest: Int) async throws(LinkError) -> (kind: UInt8, body: Data) in
        let header = try await Self.read(Framing.headerSize, from: stream)
        let (length, kind) = try Self.unframe(header, longest: longest)
        let body = length == 0 ? Data() : try await Self.read(length, from: stream)
        return (kind, body)
      }
    )
  }

  package static func unframe(_ header: Data, longest: Int) throws(LinkError) -> (length: Int, kind: UInt8) {
    guard let (length, kind) = try? Framing.header(header, on: Message.lane), length <= longest else {
      throw .garbled
    }
    return (length, kind)
  }

  private static func read(_ count: Int, from stream: QUIC.Stream<QUICStream>) async throws(LinkError) -> Data {
    let content: Data
    do {
      content = try await stream.receive(exactly: count).content
    } catch {
      throw .closed
    }
    // A stream that ended, or a receive that was cancelled, hands back what it had: the lane is over.
    guard content.count == count else {
      throw .closed
    }
    return content
  }
}
