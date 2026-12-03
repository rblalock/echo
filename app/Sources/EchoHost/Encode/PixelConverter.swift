import CoreVideo
import VideoToolbox

/// Turns captured BGRA into 4:4:4 YCbCr in one hardware pass: the encoder silently drops to 4:2:0 when handed BGRA.
final class PixelConverter {
  private let session: VTPixelTransferSession
  private let pool: CVPixelBufferPool

  /// Creates a converter for pictures of one size.
  ///
  /// - Parameters:
  ///   - width: The width in pixels.
  ///   - height: The height in pixels.
  init?(width: Int, height: Int) {
    var session: VTPixelTransferSession?
    var pool: CVPixelBufferPool?
    let attributes: [CFString: Any] = [
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_444YpCbCr8BiPlanarVideoRange,
      kCVPixelBufferWidthKey: width,
      kCVPixelBufferHeightKey: height,
      kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
    ]
    // Unsafe: both calls write the object they make through a pointer to a local that outlives the call.
    guard unsafe VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session) == noErr,
      unsafe CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool) == kCVReturnSuccess,
      let session, let pool
    else {
      Log.picture.error("The 4:4:4 converter couldn't start")
      return nil
    }
    // The viewer's shader decodes BT.709; any other matrix would shift every colour.
    let status = VTSessionSetProperty(
      session,
      key: kVTPixelTransferPropertyKey_DestinationYCbCrMatrix,
      value: kCVImageBufferYCbCrMatrix_ITU_R_709_2
    )
    guard status == noErr else {
      Log.picture.error("The converter refused the BT.709 matrix: \(status, privacy: .public)")
      VTPixelTransferSessionInvalidate(session)
      return nil
    }
    self.session = session
    self.pool = pool
  }

  /// Converts one picture.
  ///
  /// - Parameter source: A captured BGRA picture of this converter's size.
  /// - Returns: The 4:4:4 picture, or nil when conversion failed.
  func convert(_ source: CVPixelBuffer) -> CVPixelBuffer? {
    var destination: CVPixelBuffer?
    // Unsafe: the pool writes the buffer it hands out through a pointer to a local that outlives the call.
    guard unsafe CVPixelBufferPoolCreatePixelBuffer(nil, pool, &destination) == kCVReturnSuccess, let destination,
      VTPixelTransferSessionTransferImage(session, from: source, to: destination) == noErr
    else {
      return nil
    }
    return destination
  }

  deinit {
    VTPixelTransferSessionInvalidate(session)
  }
}
