import EchoWire
import Foundation
import Network

extension SideStream {
  /// A side stream on a QUIC stream past its lane byte: a header, then exactly its body, until the other Mac ends its
  /// direction between two messages.
  ///
  /// - Parameter hold: What holds the stream, and lets it go.
  init(holding hold: SideHold<QUIC.Stream<QUICStream>>) {
    self.init(
      send: { (message: Data) async throws(LinkError) in
        guard !hold.isFinished else {
          throw .closed
        }
        try await Self.send(message, on: hold)
      },
      receive: { (longest: Int) async throws(LinkError) -> (kind: UInt8, body: Data)? in
        guard let header = try await Self.read(Framing.headerSize, from: hold) else {
          return nil
        }
        let (length, kind) = try LaneStream<Message>.unframe(header, longest: longest)
        guard length > 0 else {
          return (kind, Data())
        }
        // The other Mac ended its direction inside a message.
        guard let body = try await Self.read(length, from: hold) else {
          throw .garbled
        }
        return (kind, body)
      },
      finish: { () async throws(LinkError) in
        guard hold.finishing() else {
          return
        }
        try await Self.send(Data(), on: hold, endOfStream: true)
      },
      end: {
        if hold.finishing() {
          try? await Self.send(Data(), on: hold, endOfStream: true)
        }
        hold.release()
      }
    )
  }

  /// Opens a stream of this lane on the connection, the viewer's side. The stream is held from the moment it opens, so
  /// one given up on its way, as one past its deadline, is let go or kept by the same rule as one whose transfer ended.
  ///
  /// - Parameters:
  ///   - connection: The connection.
  ///   - alive: Whether a stream and its connection are both still up, asked of the stream, never holding it.
  /// - Returns: The side stream, its lane byte sent.
  /// - Throws: ``LinkError/closed`` when the connection has ended or the caller was cancelled.
  static func open(
    on connection: NetworkConnection<QUIC>,
    alive: @escaping @Sendable (QUIC.Stream<QUICStream>) -> Bool
  ) async throws(LinkError) -> SideStream {
    let hold: SideHold<QUIC.Stream<QUICStream>>
    do {
      hold = .opened(try await connection.openStream(), alive: alive)
    } catch {
      throw .closed
    }
    do throws(LinkError) {
      try await send(Data([Message.lane.rawValue]), on: hold)
    } catch {
      hold.release()
      throw error
    }
    return SideStream(holding: hold)
  }

  // Sends as `ShieldedSend` does, with the stream only while the send runs.
  private static func send(
    _ data: Data,
    on hold: SideHold<QUIC.Stream<QUICStream>>,
    endOfStream: Bool = false
  ) async throws(LinkError) {
    try await ShieldedSend.send {
      await hold.lending { stream in
        (try? await stream.send(data, endOfStream: endOfStream)) != nil
      } ?? false
    }
  }

  // Exactly `count` bytes, or nil when the other Mac ended its direction before the first of them.
  private static func read(
    _ count: Int,
    from hold: SideHold<QUIC.Stream<QUICStream>>
  ) async throws(LinkError) -> Data? {
    guard !hold.hasHeardEnd else {
      return nil
    }
    let received = await hold.lending { stream -> (content: Data, ended: Bool)? in
      do {
        let received = try await stream.receive(exactly: count)
        return (received.content, received.metadata.endOfStream)
      } catch {
        return nil
      }
    }
    guard let (content, ended) = received ?? nil else {
      throw .closed
    }
    if ended {
      hold.heardEnd()
    }
    if content.count == count {
      return content
    }
    // A stream that ended hands back what it had, and a cancelled receive the same: only the end tells them apart.
    guard hold.hasHeardEnd else {
      throw .closed
    }
    guard content.isEmpty else {
      throw .garbled
    }
    return nil
  }
}
