/// What the picture did over the last second, for the log: captures, frames sent and how many were sharpening steps,
/// their bytes and mean QP, with what the schedule believed of the link. So how a session went can be read on the
/// shared Mac, beside what the viewer logs of what it showed.
struct PictureTally {
  private static let every: UInt64 = 1_000_000_000

  private var since: UInt64?
  private var captures = 0
  private var frames = 0
  private var sharpened = 0
  private var bytes = 0
  private var quantizers = 0
  private var encoding: UInt64 = 0

  /// A capture arrived.
  mutating func captured() {
    captures += 1
  }

  /// A frame left.
  ///
  /// - Parameters:
  ///   - bytes: Its size.
  ///   - qp: Its quantizer.
  ///   - sharpening: Whether it was a sharpening step.
  ///   - encoding: How long the encoder took on it.
  ///   - at: Host time.
  mutating func sent(bytes: Int, qp: UInt8, sharpening: Bool, encoding: UInt64, at: UInt64) {
    self.encoding += encoding
    since = since ?? at
    frames += 1
    sharpened += sharpening ? 1 : 0
    self.bytes += bytes
    quantizers += Int(qp)
  }

  /// The line for the second just ended, once a second has passed since the first frame of it; nil until then.
  ///
  /// - Parameters:
  ///   - now: Host time.
  ///   - rate: The link's rate as the schedule believes it, in bytes a second.
  ///   - roundTrip: The path's round trip, once measured.
  ///   - size: The stream's size, as the log shows it.
  /// - Returns: The line, after which the tally starts over.
  mutating func line(at now: UInt64, rate: Int, roundTrip: UInt64?, size: String) -> String? {
    guard let since, now >= since + Self.every, frames > 0 else {
      return nil
    }
    let trip = roundTrip.map { "\($0 / 1_000_000) ms" } ?? "-"
    let sent = "\(frames) frames (\(sharpened) sharpening), \(bytes / 1_000) KB, QP \(quantizers / frames)"
    let encode = encoding / UInt64(frames) / 1_000_000
    let link = "link \(rate / 1_000) KB/s, round trip \(trip)"
    let line = "\(captures) captures, \(sent), encode \(encode) ms at \(size), \(link)"
    self = PictureTally()
    return line
  }
}
