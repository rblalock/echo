import AppKit
import CoreMedia
import ScreenCaptureKit

/// ScreenCaptureKit's stream of one display in sRGB, without Echo's windows showing another Mac, and with the pointer
/// only for a viewer that watches. Each new picture goes to `deliver` on the capture queue, with the host time it was
/// on screen and what changed in it; a still screen delivers nothing.
final class ScreenStream: NSObject, SCStreamOutput {
  // Sixty a second: what a desktop's changes need, and more than the link carries anyway, as frames are paced to it;
  // faster, on a 120 Hz display, would only spend power.
  private static let fastest = CMTime(value: 1, timescale: 60)
  // The picture keeps only the newest capture, so one buffer is ever held here; the rest are ScreenCaptureKit's to
  // fill while that one is converted.
  private static let depth = 3

  private let stream: SCStream
  private let stops: StreamStops
  private let deliver: (CVPixelBuffer, UInt64, ChangedArea) -> Void
  private var reportedNoRects = false
  private let showingPointer: Bool

  /// Creates a stream, not yet started.
  ///
  /// - Parameters:
  ///   - display: The display.
  ///   - hidden: Windows left out of the picture.
  ///   - showingPointer: Whether the pointer is drawn in the picture.
  ///   - size: The picture's size in pixels.
  ///   - queue: The capture queue, where pictures arrive.
  ///   - deliver: Receives each new picture.
  ///   - stopped: Called when macOS stops the stream, on no particular thread.
  init?(
    display: SCDisplay,
    hiding hidden: [SCWindow],
    showingPointer: Bool,
    size: StreamSize,
    queue: DispatchQueue,
    deliver: @escaping (CVPixelBuffer, UInt64, ChangedArea) -> Void,
    stopped: @escaping @Sendable (HostError) -> Void
  ) {
    let configuration = Self.configuration(size: size, showingPointer: showingPointer)
    let filter = SCContentFilter(display: display, excludingWindows: hidden)
    let stops = StreamStops(stopped)
    let stream = SCStream(filter: filter, configuration: configuration, delegate: stops)
    self.stream = stream
    self.stops = stops
    self.showingPointer = showingPointer
    self.deliver = deliver
    super.init()
    do {
      try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
    } catch {
      return nil
    }
  }

  /// Starts capturing.
  ///
  /// - Throws: ``HostError/screenRecordingOff`` when the person hasn't allowed it, ``HostError/captureFailed`` when
  ///   ScreenCaptureKit fails otherwise.
  func start() async throws(HostError) {
    do {
      try await stream.startCapture()
    } catch {
      throw StreamStops.reason(error, screenRecording: CGPreflightScreenCaptureAccess())
    }
  }

  /// Captures at another size from now on, without stopping: what is left out stays left out. Pictures already on
  /// their way still come at the old size.
  ///
  /// - Parameter size: The new size.
  /// - Returns: Whether the stream took it.
  func resize(to size: StreamSize) async -> Bool {
    let configuration = Self.configuration(size: size, showingPointer: showingPointer)
    do {
      try await stream.updateConfiguration(configuration)
      return true
    } catch {
      Log.picture.error("The stream couldn't change size, so it starts again: \(error, privacy: .public)")
      return false
    }
  }

  private static func configuration(size: StreamSize, showingPointer: Bool) -> SCStreamConfiguration {
    let configuration = SCStreamConfiguration()
    configuration.width = size.width
    configuration.height = size.height
    configuration.pixelFormat = kCVPixelFormatType_32BGRA
    // Unsafe: an imported Core Graphics constant, never written.
    unsafe configuration.colorSpaceName = CGColorSpace.sRGB
    configuration.showsCursor = showingPointer
    configuration.captureResolution = .best
    configuration.minimumFrameInterval = fastest
    configuration.queueDepth = depth
    return configuration
  }

  /// Leaves out these windows from now on, as one opens or closes.
  ///
  /// - Parameters:
  ///   - hidden: The windows.
  ///   - display: The display captured.
  /// - Returns: Whether the stream took the new filter.
  func hide(_ hidden: [SCWindow], on display: SCDisplay) async -> Bool {
    do {
      try await stream.updateContentFilter(SCContentFilter(display: display, excludingWindows: hidden))
      return true
    } catch {
      Log.picture.error("The stream didn't take what it leaves out: \(error, privacy: .public)")
      return false
    }
  }

  /// Stops capturing.
  func stop() async {
    try? await stream.stopCapture()
  }

  func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, Self.isNew(sample), let picture = sample.imageBuffer else {
      return
    }
    let time = sample.presentationTimeStamp.convertScale(1_000_000_000, method: .roundHalfAwayFromZero)
    let changed = ChangedArea(
      changed(in: sample),
      width: CVPixelBufferGetWidth(picture),
      height: CVPixelBufferGetHeight(picture)
    )
    deliver(picture, UInt64(max(0, time.value)), changed)
  }

  // ScreenCaptureKit also sends idle and blank samples; only these hold a new picture.
  private static func isNew(_ sample: CMSampleBuffer) -> Bool {
    let key = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(
      rawValue: SCStreamFrameInfo.status.rawValue as CFString
    )
    let info = sample.sampleAttachments.first?[key]
    guard let raw = info as? Int, let status = SCFrameStatus(rawValue: raw) else {
      return false
    }
    return status == .complete || status == .started
  }

  // The redrawn and moved rectangles, in pixels; nil when ScreenCaptureKit gave none, and the whole picture counts.
  // The header documents them as CGRect in NSValue; dictionaries are taken too, as other macOS versions give them.
  private func changed(in sample: CMSampleBuffer) -> [CGRect]? {
    let key = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(
      rawValue: SCStreamFrameInfo.dirtyRects.rawValue as CFString
    )
    let value = sample.sampleAttachments.first?[key]
    let values = value as? [NSValue]
    let dictionaries = value as? [CFDictionary]
    let rects = values?.map(\.rectValue) ?? dictionaries?.compactMap { CGRect(dictionaryRepresentation: $0) }
    guard let rects else {
      if !reportedNoRects {
        reportedNoRects = true
        Log.picture.error("ScreenCaptureKit gave no changed rectangles; every frame counts as the whole screen")
      }
      return nil
    }
    return rects
  }
}
