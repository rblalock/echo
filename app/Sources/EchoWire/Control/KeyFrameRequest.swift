/// The viewer can't decode what follows, such as after a decode error, and asks for a key frame.
public struct KeyFrameRequest: WireMessage {
  static let kind: UInt8 = 10

  /// The generation of the frames it lost.
  public var generation: UInt32

  /// Creates the request.
  ///
  /// - Parameter generation: The generation of the frames it lost.
  public init(generation: UInt32) {
    self.generation = generation
  }

  init(from reader: inout ByteReader) throws(WireError) {
    generation = try reader.u32()
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(generation)
  }
}
