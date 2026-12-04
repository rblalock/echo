import EchoWire
import Foundation

/// One stream of a side lane: one transfer, in both directions, opened by the viewer. Each Mac ends its direction with
/// ``finish()`` when it has no more to send, and reads the other's until ``next()`` says it ended. A seam: QUIC carries
/// it between Macs, and pipes in memory carry it in tests.
///
/// Whoever holds one calls ``end()`` once its transfer is over, however it went: that is what lets the stream go, and
/// on QUIC the other Mac can open a new one only once an earlier one was let go.
public struct SideStream<Message: LaneMessage>: Sendable {
  private let sendBytes: @Sendable (Data) async throws(LinkError) -> Void
  private let receiveBody: @Sendable (Int) async throws(LinkError) -> (kind: UInt8, body: Data)?
  private let finishSending: @Sendable () async throws(LinkError) -> Void
  private let ending: @Sendable () async -> Void

  /// Creates a side stream from its parts.
  ///
  /// - Parameters:
  ///   - send: Sends one framed message.
  ///   - receive: Waits for the next message no longer than the given length, split into kind and body; nil once the
  ///     other Mac ended its direction.
  ///   - finish: Ends this Mac's direction.
  ///   - end: Ends this Mac's direction if it hasn't, then lets the stream go.
  public init(
    send: @escaping @Sendable (Data) async throws(LinkError) -> Void,
    receive: @escaping @Sendable (Int) async throws(LinkError) -> (kind: UInt8, body: Data)?,
    finish: @escaping @Sendable () async throws(LinkError) -> Void,
    end: @escaping @Sendable () async -> Void
  ) {
    sendBytes = send
    receiveBody = receive
    finishSending = finish
    ending = end
  }

  /// Sends one message.
  ///
  /// - Parameter message: The message.
  /// - Throws: ``LinkError/closed`` when the stream or the connection has ended, or this Mac finished its direction.
  public func send(_ message: Message) async throws(LinkError) {
    try await sendBytes(message.encoded())
  }

  /// Waits for the next message.
  ///
  /// - Returns: The message, or nil once the other Mac ended its direction.
  /// - Throws: ``LinkError/closed`` when the stream or the connection ends otherwise, ``LinkError/garbled`` when the
  ///   bytes aren't a message of this lane.
  public func next() async throws(LinkError) -> Message? {
    guard let (kind, body) = try await receiveBody(Message.lane.longest) else {
      return nil
    }
    do {
      return try Message.decode(kind: kind, body: body)
    } catch {
      throw .garbled
    }
  }

  /// Ends this Mac's direction: it sends nothing more, and the other Mac's ``next()`` returns nil once it has read
  /// what came before. Finishing twice changes nothing.
  ///
  /// - Throws: ``LinkError/closed`` when the stream or the connection has ended.
  public func finish() async throws(LinkError) {
    try await finishSending()
  }

  /// Done with the stream, however its transfer went: this Mac's direction ends if it hadn't, and the stream is let
  /// go once no send or receive still runs on it, so a reader still waiting is cancelled first. Call it once; after
  /// it, nothing more is sent or read.
  public func end() async {
    await ending()
  }
}
