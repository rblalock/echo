/// The picture lately, as the stats overlay shows it: rates over the last second, times over the last five; nil
/// times mean no new picture was shown.
public struct StatsSummary: Equatable, Sendable {
  /// Frames shown in the last second.
  public var framesPerSecond: Int
  /// The median time from the shared Mac's screen to this one's.
  public var glass: Duration?
  /// The 95th percentile of the same: how slow the slow frames were.
  public var glassSlowest: Duration?
  /// New pictures that took longer than 150 ms from screen to screen.
  public var late: Int
  /// The median encode time on the shared Mac.
  public var encode: Duration?
  /// The median time sending and on the network.
  public var network: Duration?
  /// The median decode time here.
  public var decode: Duration?
  /// The median time from decoded to on screen.
  public var present: Duration?
  /// Bytes of picture received in the last second.
  public var bytesPerSecond: Int
  /// The quantizer of the newest frame.
  public var qp: UInt8

  /// Creates a summary.
  ///
  /// - Parameters:
  ///   - framesPerSecond: Frames shown in the last second.
  ///   - glass: The median glass-to-glass time.
  ///   - glassSlowest: Its 95th percentile.
  ///   - late: New pictures slower than 150 ms.
  ///   - encode: The median encode time.
  ///   - network: The median network time.
  ///   - decode: The median decode time.
  ///   - present: The median present time.
  ///   - bytesPerSecond: Bytes in the last second.
  ///   - qp: The newest quantizer.
  public init(
    framesPerSecond: Int,
    glass: Duration?,
    glassSlowest: Duration?,
    late: Int,
    encode: Duration?,
    network: Duration?,
    decode: Duration?,
    present: Duration?,
    bytesPerSecond: Int,
    qp: UInt8
  ) {
    self.framesPerSecond = framesPerSecond
    self.glass = glass
    self.glassSlowest = glassSlowest
    self.late = late
    self.encode = encode
    self.network = network
    self.decode = decode
    self.present = present
    self.bytesPerSecond = bytesPerSecond
    self.qp = qp
  }
}
