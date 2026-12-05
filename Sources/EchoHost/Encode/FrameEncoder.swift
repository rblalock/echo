import CoreMedia
import EchoLink
import VideoToolbox

/// The hardware HEVC encoder in low-latency mode, 4:4:4, no reordering, at a QP chosen per frame.
final class FrameEncoder {
  private let session: VTCompressionSession
  private var count: Int64 = 0

  /// Creates an encoder for pictures of one size.
  ///
  /// - Parameters:
  ///   - width: The width in pixels.
  ///   - height: The height in pixels.
  init?(width: Int, height: Int) {
    let specification: [CFString: Any] = [
      kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true,
      kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true,
    ]
    var session: VTCompressionSession?
    // Unsafe: the session is written through a pointer to a local that outlives the call.
    let status = unsafe VTCompressionSessionCreate(
      allocator: nil,
      width: Int32(width),
      height: Int32(height),
      codecType: kCMVideoCodecType_HEVC,
      encoderSpecification: specification as CFDictionary,
      imageBufferAttributes: nil,
      compressedDataAllocator: nil,
      outputCallback: nil,
      refcon: nil,
      compressionSessionOut: &session
    )
    guard status == noErr, let session else {
      Log.picture.error("The hardware encoder couldn't start: \(status, privacy: .public)")
      return nil
    }
    let properties: [CFString: Any] = [
      kVTCompressionPropertyKey_RealTime: true,
      kVTCompressionPropertyKey_AllowFrameReordering: false,
      kVTCompressionPropertyKey_ProfileLevel: "HEVC_Main444_AutoLevel",
      // Key frames only when asked: one costs as much as twenty typing frames.
      kVTCompressionPropertyKey_MaxKeyFrameInterval: Int32.max,
    ]
    for (key, value) in properties {
      // Without any of these the stream silently loses 4:4:4, adds delay or sends key frames unasked.
      let status = VTSessionSetProperty(session, key: key, value: value as CFTypeRef)
      guard status == noErr else {
        Log.picture.error("The encoder refused \(key as String, privacy: .public): \(status, privacy: .public)")
        VTCompressionSessionInvalidate(session)
        return nil
      }
    }
    VTCompressionSessionPrepareToEncodeFrames(session)
    self.session = session
  }

  /// Encodes one picture; `done` gets the frame, or nil when the encoder dropped it, on the encoder's thread.
  ///
  /// - Parameters:
  ///   - picture: A 4:4:4 picture of this encoder's size.
  ///   - request: Which frame it becomes, and how.
  ///   - done: Receives the result.
  func encode(_ picture: CVPixelBuffer, as request: EncodeRequest, done: @escaping @Sendable (EncodedFrame?) -> Void) {
    let options: [CFString: Any] = [
      kVTEncodeFrameOptionKey_BaseFrameQP: Int(request.qp),
      kVTEncodeFrameOptionKey_ForceKeyFrame: request.key,
    ]
    count += 1
    let status = VTCompressionSessionEncodeFrame(
      session,
      imageBuffer: picture,
      presentationTimeStamp: CMTime(value: count, timescale: 60),
      duration: .invalid,
      frameProperties: options as CFDictionary,
      infoFlagsOut: nil
    ) { status, _, sample in
      guard status == noErr, let sample else {
        done(nil)
        return
      }
      done(Self.frame(from: sample, request))
    }
    if status != noErr {
      done(nil)
    }
  }

  private static func frame(from sample: CMSampleBuffer, _ request: EncodeRequest) -> EncodedFrame? {
    guard let block = sample.dataBuffer, let units = units(of: block) else {
      return nil
    }
    let isKey = sample.sampleAttachments.first?[.notSync] as? Bool != true
    let parameterSets = isKey ? sample.formatDescription.map { Array($0.parameterSets) } ?? [] : []
    return EncodedFrame(
      id: request.id,
      generation: request.generation,
      qp: request.qp,
      isKey: isKey,
      isSharpening: request.sharpening,
      parameterSets: parameterSets,
      units: units,
      capturedAt: request.capturedAt,
      encodedAt: HostTime.now()
    )
  }

  // The encoder's output in place, without a copy: the only copy of compressed bytes is into the message that leaves.
  private static func units(of block: CMBlockBuffer) -> Data? {
    var length = 0
    var pointer: UnsafeMutablePointer<CChar>?
    // Unsafe: the pointer is into `block`, which the deallocator keeps alive for as long as the data lives.
    guard CMBlockBufferIsRangeContiguous(block, atOffset: 0, length: 0),
      unsafe CMBlockBufferGetDataPointer(
        block,
        atOffset: 0,
        lengthAtOffsetOut: nil,
        totalLengthOut: &length,
        dataPointerOut: &pointer
      ) == kCMBlockBufferNoErr,
      let pointer = unsafe pointer
    else {
      return try? block.dataBytes()
    }
    return unsafe Data(bytesNoCopy: pointer, count: length, deallocator: .custom { _, _ in _ = block })
  }

  deinit {
    VTCompressionSessionInvalidate(session)
  }
}
