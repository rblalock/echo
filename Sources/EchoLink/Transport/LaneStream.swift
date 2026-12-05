import EchoWire
import Foundation

/// One lane of a link: its messages, in order, on their own stream. A seam: QUIC carries it between Macs, and a pipe
/// in memory carries it in tests.
public struct LaneStream<Message: LaneMessage>: Sendable {
  private let sendBytes: @Sendable (Data) async throws(LinkError) -> Void
  private let receiveBody: @Sendable (Int) async throws(LinkError) -> (kind: UInt8, body: Data)

  /// Creates a lane from its two halves.
  ///
  /// - Parameters:
  ///   - send: Sends one framed message.
  ///   - receive: Waits for the next message no longer than the given length, split into kind and body.
  public init(
    send: @escaping @Sendable (Data) async throws(LinkError) -> Void,
    receive: @escaping @Sendable (Int) async throws(LinkError) -> (kind: UInt8, body: Data)
  ) {
    sendBytes = send
    receiveBody = receive
  }

  /// Sends one message.
  ///
  /// - Parameter message: The message.
  /// - Throws: ``LinkError/closed`` when the connection has ended.
  public func send(_ message: Message) async throws(LinkError) {
    try await sendBytes(message.encoded())
  }

  /// Waits for the next message.
  ///
  /// - Parameter longest: The longest body accepted now, such as a few hundred bytes before two Macs are paired;
  ///   the lane's own limit otherwise.
  /// - Returns: The message.
  /// - Throws: ``LinkError/closed`` when the connection ends, ``LinkError/otherVersion(newer:)`` when the other Mac's
  ///   first message is from another version, ``LinkError/garbled`` when the bytes aren't a message of this lane.
  public func receive(longest: Int = Message.lane.longest) async throws(LinkError) -> Message {
    let (kind, body) = try await receiveBody(longest)
    do {
      return try Message.decode(kind: kind, body: body)
    } catch .otherVersion(let version) {
      throw .otherVersion(newer: version > WireVersion.current)
    } catch {
      throw .garbled
    }
  }

  /// A header's length and kind, refused when it isn't this lane's or is longer than `longest`.
  package static func unframe(_ header: Data, longest: Int) throws(LinkError) -> (length: Int, kind: UInt8) {
    guard let (length, kind) = try? Framing.header(header, on: Message.lane), length <= longest else {
      throw .garbled
    }
    return (length, kind)
  }
}

#if DEBUG
  extension LaneStream {
    /// The same lane, carrying nothing either way while `fault` holds the link numbered `number`.
    ///
    /// - Parameters:
    ///   - fault: The fault.
    ///   - number: The link's number with it.
    /// - Returns: The lane.
    func held(by fault: LinkFault, as number: Int) -> LaneStream {
      LaneStream(
        send: { [sendBytes] (bytes: Data) async throws(LinkError) in
          try await fault.pass(number)
          try await sendBytes(bytes)
        },
        receive: { [receiveBody] (longest: Int) async throws(LinkError) -> (kind: UInt8, body: Data) in
          let message = try await receiveBody(longest)
          try await fault.pass(number)
          return message
        }
      )
    }
  }
#endif
