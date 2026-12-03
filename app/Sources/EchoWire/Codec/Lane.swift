/// One stream of the connection. Each starts with this byte, then carries messages of its own kinds.
public enum Lane: UInt8, Sendable, CaseIterable {
  /// Hello, pairing, the viewport, notices, clock probes and the shared Mac's clipboard.
  case control = 1
  /// Keys, pointer, scroll, frame acknowledgements and the viewer's clipboard, from the viewer.
  case input = 2
  /// Encoded frames, from the shared Mac.
  case video = 3

  /// Reads the byte a stream starts with.
  ///
  /// - Parameter byte: The stream's first byte.
  /// - Throws: ``WireError/unknownLane(_:)`` when it names no lane.
  public init(byte: UInt8) throws(WireError) {
    guard let lane = Lane(rawValue: byte) else {
      throw .unknownLane(byte)
    }
    self = lane
  }

  /// The longest message body this lane accepts, so a bad length can't make a reader wait for gigabytes.
  public var longest: Int {
    switch self {
    // Room for clipboard text and its header; every other message is far smaller.
    case .control, .input:
      ClipboardText.longest + 64
    // A key frame of a 6K screen at the finest QP is about 2 MB; this leaves room for any display.
    case .video:
      16 * 1024 * 1024
    }
  }
}
