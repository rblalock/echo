import Foundation

/// One encoded picture of the shared Mac, the only message on the video lane.
public struct Frame: WireMessage, LaneMessage {
  static let kind: UInt8 = 1
  // HEVC's whole quantizer range; lower is finer.
  static let qps: ClosedRange<UInt8> = 0...51
  private static let headSize = 27

  /// The video lane.
  public static let lane = Lane.video

  /// Grows by one with each frame of a session.
  public let id: UInt32
  /// The ``StreamStarted`` generation this frame belongs to.
  public let generation: UInt32
  /// Key frame, sharpening.
  public let flags: FrameFlags
  /// The quantizer it was encoded at, 0 to 51; lower is finer.
  public let qp: UInt8
  /// When the screen was captured, in nanoseconds of the shared Mac's host time.
  public let capturedAt: UInt64
  /// When encoding finished, in nanoseconds of the shared Mac's host time.
  public let encodedAt: UInt64
  /// HEVC's parameter sets (VPS, SPS, PPS), on key frames only.
  public let parameterSets: [Data]
  /// The access unit as the encoder made it: NAL units, each after its 4-byte big-endian length.
  public let units: Data

  var capacity: Int {
    Framing.headerSize + Self.headSize + parameterSets.reduce(0) { $0 + 2 + $1.count } + units.count
  }

  /// Creates a frame; fails when it can't go on the video lane: flags or a QP this version doesn't define, more
  /// than 255 parameter sets, one over 65,535 bytes, or the whole over the lane's limit.
  ///
  /// - Parameters:
  ///   - id: Grows by one with each frame.
  ///   - generation: The stream it belongs to.
  ///   - flags: Key frame, sharpening.
  ///   - qp: The quantizer it was encoded at.
  ///   - capturedAt: When the screen was captured.
  ///   - encodedAt: When encoding finished.
  ///   - parameterSets: HEVC's parameter sets, on key frames only.
  ///   - units: The access unit.
  public init?(
    id: UInt32,
    generation: UInt32,
    flags: FrameFlags,
    qp: UInt8,
    capturedAt: UInt64,
    encodedAt: UInt64,
    parameterSets: [Data],
    units: Data
  ) {
    self.id = id
    self.generation = generation
    self.flags = flags
    self.qp = qp
    self.capturedAt = capturedAt
    self.encodedAt = encodedAt
    self.parameterSets = parameterSets
    self.units = units
    // Parameter sets come with key frames only, which decode alone.
    guard Self.isDefined(flags, qp), parameterSets.isEmpty || flags.contains(.keyFrame),
      parameterSets.count <= Int(UInt8.max),
      parameterSets.allSatisfy({ $0.count <= Int(UInt16.max) }),
      capacity - Framing.headerSize <= Self.lane.longest
    else {
      return nil
    }
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    generation = try reader.u32()
    flags = FrameFlags(rawValue: try reader.u8())
    qp = try reader.u8()
    guard Self.isDefined(flags, qp) else {
      throw .unknownValue
    }
    capturedAt = try reader.u64()
    encodedAt = try reader.u64()
    var parameterSets: [Data] = []
    for _ in 0..<(try reader.u8()) {
      parameterSets.append(try reader.bytes(Int(try reader.u16())))
    }
    guard parameterSets.isEmpty || flags.contains(.keyFrame) else {
      throw .unknownValue
    }
    self.parameterSets = parameterSets
    units = reader.rest()
  }

  /// Reads a frame; its parameter sets and units share the message's storage.
  ///
  /// - Parameters:
  ///   - kind: The kind from its header.
  ///   - body: The bytes after its header.
  /// - Returns: The frame.
  /// - Throws: ``WireError`` when the kind or the body isn't a frame.
  public static func decode(kind: UInt8, body: Data) throws(WireError) -> Frame {
    guard kind == Self.kind else {
      throw .unknownKind(kind)
    }
    return try Framing.decode(Frame.self, from: body)
  }

  /// The frame as it goes on the video lane, written into one buffer of its size.
  public func encoded() -> Data {
    Framing.encode(self)
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.u32(generation)
    writer.u8(flags.rawValue)
    writer.u8(qp)
    writer.u64(capturedAt)
    writer.u64(encodedAt)
    writer.u8(UInt8(parameterSets.count))
    for set in parameterSets {
      writer.u16(UInt16(set.count))
      writer.bytes(set)
    }
    writer.bytes(units)
  }

  private static func isDefined(_ flags: FrameFlags, _ qp: UInt8) -> Bool {
    FrameFlags.known.isSuperset(of: flags) && qps.contains(qp)
  }
}
