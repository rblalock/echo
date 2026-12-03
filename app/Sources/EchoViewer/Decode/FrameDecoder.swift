import CoreMedia
import EchoWire
import VideoToolbox

/// The hardware HEVC decoder, giving 4:4:4 pictures Metal can read. It starts at a key frame and starts again when the
/// parameter sets change, as they do when the stream's size does.
final class FrameDecoder {
  private var format: CMFormatDescription?
  private var session: VTDecompressionSession?

  /// Decodes one frame, at once.
  ///
  /// - Parameter frame: The frame.
  /// - Returns: The picture, or nil when it can't be decoded, such as before the first key frame.
  func decode(_ frame: Frame) -> CVPixelBuffer? {
    if !frame.parameterSets.isEmpty {
      prepare(frame.parameterSets)
    }
    guard let format, let session else {
      return nil
    }
    let units = frame.units
    let picture: CVPixelBuffer? = CMReadOnlyDataBlockBuffer(units)
      .withUnsafeBlockBuffer { block in
        guard
          let sample = try? CMSampleBuffer(
            dataBuffer: block,
            formatDescription: format,
            numSamples: 1,
            sampleTimings: [],
            sampleSizes: [units.count]
          )
        else {
          return nil
        }
        return Self.decode(sample, with: session)
      }
    // A session that failed fails again; the next key frame makes a new one.
    if picture == nil, frame.flags.contains(.keyFrame) {
      Log.picture.error("A key frame didn't decode; the decoder starts again at the next one")
      reset()
    }
    return picture
  }

  // Without the asynchronous flag, decoding finishes, and the handler runs, before the call returns.
  private static func decode(_ sample: CMSampleBuffer, with session: VTDecompressionSession) -> sending CVPixelBuffer? {
    nonisolated(unsafe) var picture: CVPixelBuffer?
    let status = VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) {
      status,
      _,
      image,
      _,
      _,
      _ in
      if status == noErr {
        unsafe picture = image
      }
    }
    return status == noErr ? unsafe picture : nil
  }

  private func prepare(_ parameterSets: [Data]) {
    guard let next = try? CMFormatDescription(hevcParameterSets: parameterSets) else {
      return
    }
    if session != nil, let format, CMFormatDescriptionEqual(format, otherFormatDescription: next) {
      return
    }
    reset()
    let attributes: [CFString: Any] = [
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_444YpCbCr8BiPlanarVideoRange,
      kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
      kCVPixelBufferMetalCompatibilityKey: true,
    ]
    let specification: [CFString: Any] = [kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder: true]
    var made: VTDecompressionSession?
    // Unsafe: the session is written through a pointer to a local that outlives the call.
    let status = unsafe VTDecompressionSessionCreate(
      allocator: nil,
      formatDescription: next,
      decoderSpecification: specification as CFDictionary,
      imageBufferAttributes: attributes as CFDictionary,
      decompressionSessionOut: &made
    )
    guard status == noErr, let made else {
      Log.picture.error("The hardware decoder couldn't start: \(status, privacy: .public)")
      return
    }
    format = next
    session = made
    VTSessionSetProperty(made, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
  }

  private func reset() {
    if let session {
      VTDecompressionSessionInvalidate(session)
    }
    session = nil
    format = nil
  }

  deinit {
    if let session {
      VTDecompressionSessionInvalidate(session)
    }
  }
}
