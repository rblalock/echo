import EchoWire

extension Capturing {
  /// The screen through ScreenCaptureKit and the hardware encoder.
  ///
  /// - Parameters:
  ///   - hidden: Echo's windows left out of the picture.
  ///   - showingPointer: Whether the pointer is in the picture.
  /// - Returns: The capture.
  static func live(hiding hidden: HiddenWindows, showingPointer: Bool) -> Capturing {
    let picture = Picture(hiding: hidden, showingPointer: showingPointer)
    return live(picture, streams: picture.attach())
  }

  // The picture as one session uses it: its own streams, and its own watch on the displays.
  private static func live(
    _ picture: Picture,
    streams: (frames: AsyncStream<EncodedFrame>, notices: AsyncStream<Notice>)
  ) -> Capturing {
    let watch = DisplayWatch()
    return Capturing(
      displays: { () async throws(HostError) in try await Screen.current().described },
      start: { viewport async throws(HostError) in try await picture.start(for: viewport) },
      acknowledged: { picture.acknowledge($0, at: $1) },
      probed: { picture.probed($0, oneWay: $1, at: $2) },
      dropped: { picture.dropped($0) },
      blocked: { picture.blocked(at: $0) },
      sideSent: { picture.sideSent($0, at: $1) },
      keyFrame: { picture.keyFrame(for: $0) },
      finish: {
        watch.stop()
        await picture.finish()
      },
      frames: streams.frames,
      notices: streams.notices,
      displayChanges: watch.changes,
      keep: {
        watch.stop()
        await picture.hold()
        return Kept(finish: { await picture.finish() }, handOver: { live(picture, streams: picture.attach()) })
      }
    )
  }
}
