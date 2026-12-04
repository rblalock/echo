/// One stream of the connection. Each starts with this byte, then carries messages of its own kinds.
///
/// The control, input and video lanes are the session's: one stream each, for its life. The file lane is a side lane:
/// many streams, opened by the viewer, one per transfer. Byte 4 is kept for a side lane of its own, and names no lane
/// yet.
public enum Lane: UInt8, Sendable, CaseIterable {
  /// Hello, pairing, the viewport, notices, clock probes and the shared Mac's clipboard.
  case control = 1
  /// Keys, pointer, scroll, frame acknowledgements and the viewer's clipboard, from the viewer.
  case input = 2
  /// Encoded frames, from the shared Mac.
  case video = 3
  /// Files and folders, one transfer a stream, either way.
  case file = 5

  /// The lanes a session opens, one stream each for its life.
  public static let session: [Lane] = [.control, .input, .video]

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

  /// Whether this lane's streams come and go, one per transfer, rather than lasting the session.
  public var isSide: Bool {
    !Self.session.contains(self)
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
    // A piece of a file is the largest message: an entry with two paths of 32 long names is about 16 KB.
    case .file:
      FileData.longest
    }
  }
}
