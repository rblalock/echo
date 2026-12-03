/// What the viewer shows: which display, at what size in its own pixels.
public struct Viewport: WireMessage {
  static let kind: UInt8 = 8

  /// The display's ID on the shared Mac.
  public var display: UInt32
  /// The picture's width in the viewer's pixels.
  public var width: UInt32
  /// The picture's height in the viewer's pixels.
  public var height: UInt32

  /// Creates a viewport.
  ///
  /// - Parameters:
  ///   - display: The display's ID on the shared Mac.
  ///   - width: The picture's width in pixels.
  ///   - height: The picture's height in pixels.
  public init(display: UInt32, width: UInt32, height: UInt32) {
    self.display = display
    self.width = width
    self.height = height
  }

  init(from reader: inout ByteReader) throws(WireError) {
    display = try reader.u32()
    width = try reader.u32()
    height = try reader.u32()
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(display)
    writer.u32(width)
    writer.u32(height)
  }
}
