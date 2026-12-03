/// One display of the shared Mac.
public struct DisplayInfo: Sendable, Equatable {
  /// The display's ID on the shared Mac.
  public var id: UInt32
  /// The display's name, as System Settings shows it.
  public var name: String
  /// Its width in pixels.
  public var pixelWidth: UInt32
  /// Its height in pixels.
  public var pixelHeight: UInt32
  /// Its width in points.
  public var pointWidth: UInt32
  /// Its height in points.
  public var pointHeight: UInt32

  /// Creates a display.
  ///
  /// - Parameters:
  ///   - id: The display's ID on the shared Mac.
  ///   - name: Its name.
  ///   - pixelWidth: Its width in pixels.
  ///   - pixelHeight: Its height in pixels.
  ///   - pointWidth: Its width in points.
  ///   - pointHeight: Its height in points.
  public init(
    id: UInt32,
    name: String,
    pixelWidth: UInt32,
    pixelHeight: UInt32,
    pointWidth: UInt32,
    pointHeight: UInt32
  ) {
    self.id = id
    self.name = name
    self.pixelWidth = pixelWidth
    self.pixelHeight = pixelHeight
    self.pointWidth = pointWidth
    self.pointHeight = pointHeight
  }

  init(from reader: inout ByteReader) throws(WireError) {
    id = try reader.u32()
    name = try reader.text()
    pixelWidth = try reader.u32()
    pixelHeight = try reader.u32()
    pointWidth = try reader.u32()
    pointHeight = try reader.u32()
  }

  func write(to writer: inout ByteWriter) {
    writer.u32(id)
    writer.text(name)
    writer.u32(pixelWidth)
    writer.u32(pixelHeight)
    writer.u32(pointWidth)
    writer.u32(pointHeight)
  }
}
