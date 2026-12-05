import EchoWire

/// One clock probe's four times: sent and back on this Mac's clock, received and replied on the other's.
struct ClockSample: Equatable {
  /// When the probe left, here.
  let sent: UInt64
  /// When it arrived there.
  let received: UInt64
  /// When the reply left there.
  let replied: UInt64
  /// When the reply arrived here.
  let back: UInt64

  /// Pairs a reply with the time it arrived.
  ///
  /// - Parameters:
  ///   - reply: The reply.
  ///   - back: When it arrived, on this Mac's clock.
  init(_ reply: ClockReply, back: UInt64) {
    sent = reply.sent
    received = reply.received
    replied = reply.replied
    self.back = back
  }

  /// The time on the network, without the time the other Mac took to reply.
  var roundTrip: Duration {
    let total = back >= sent ? back - sent : 0
    let away = replied >= received ? replied - received : 0
    return .nanoseconds(total >= away ? total - away : 0)
  }

  /// How far the other Mac's clock is ahead of this one's, assuming the trip took as long each way.
  var offset: Int64 {
    let out = Int64(bitPattern: received &- sent)
    let back = Int64(bitPattern: replied &- self.back)
    return (out / 2) &+ (back / 2)
  }
}
