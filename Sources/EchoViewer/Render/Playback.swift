import CoreVideo
import Dispatch
import EchoLink
import EchoWire

/// The viewer's picture: frames decoded and drawn on the render queue, which is this actor's executor. It keeps the
/// newest picture, so a still screen can be drawn again at a new window size.
actor Playback {
  // Unchecked: a decoded picture is never written after the decoder hands it over, and it stays on this actor.
  private struct Decoded: @unchecked Sendable {
    let picture: CVPixelBuffer
  }

  // A picture to draw, and what to tell once it reaches the screen. Unchecked as `Decoded` is.
  private struct Drawing: @unchecked Sendable {
    let picture: CVPixelBuffer
    let shown: @Sendable (UInt64) -> Void
  }

  private let queue = DispatchSerialQueue(label: "dev.theiskaa.echo.render", qos: .userInteractive)
  private let decoder = FrameDecoder()
  private var renderer: PictureSink?
  private var last: Decoded?
  private var pacing = PresentPacing<Drawing>()

  // Unsafe: the queue lives as long as this actor, which holds it.
  nonisolated var unownedExecutor: UnownedSerialExecutor {
    unsafe queue.asUnownedSerialExecutor()
  }

  /// Draws into this sink from now on, such as a window's layer.
  ///
  /// - Parameter renderer: Where pictures are drawn.
  func use(_ renderer: PictureSink) {
    self.renderer = renderer
    redraw()
  }

  /// Draws the newest picture again, as after the window changed size or came back into view.
  ///
  /// - Returns: Whether there was a picture to draw.
  @discardableResult
  func redraw() -> Bool {
    guard let last, renderer != nil else {
      return false
    }
    show(Drawing(picture: last.picture) { _ in })
    return true
  }

  /// Decodes a frame, and draws it when `draws`; `shown` gets when it was decoded and when it reached the screen, once
  /// it has. Every frame is decoded, as the next depends on it.
  ///
  /// - Parameters:
  ///   - frame: The frame.
  ///   - draws: Whether it is drawn: not while newer frames wait, or a key frame is awaited.
  ///   - shown: Receives the decode and presentation times, on no particular thread.
  /// - Returns: Whether it decoded; one that didn't needs a key frame.
  func present(
    _ frame: Frame,
    draws: Bool,
    shown: @escaping @Sendable (_ decoded: UInt64, _ presented: UInt64) -> Void
  ) -> Bool {
    let interval = Log.signposter.beginInterval("Decode", id: Log.signposter.makeSignpostID())
    let picture = decoder.decode(frame)
    Log.signposter.endInterval("Decode", interval)
    guard let picture else {
      return false
    }
    let decoded = HostTime.now()
    last = Decoded(picture: picture)
    if draws {
      show(Drawing(picture: picture) { presented in shown(decoded, presented) })
    }
    return true
  }

  // Draws now, or once the picture on its way has reached the screen or a refresh has passed, whichever `pacing` says.
  private func show(_ drawing: Drawing) {
    if let now = pacing.ready(drawing, at: HostTime.now()) {
      draw(now)
    }
    setWake()
  }

  // A wake-up that comes before the waiting picture's time, as when a landing drew the one it was set for and a newer
  // one waits, is set again for it.
  private func wake() {
    if let next = pacing.due(at: HostTime.now()) {
      draw(next)
    }
    setWake()
  }

  private func setWake() {
    guard let at = pacing.wakeToSet() else {
      return
    }
    let now = HostTime.now()
    let wait = at > now ? at - now : 0
    // Unstructured: a picture that waits is drawn at its time even if no present lands and no newer frame comes.
    Task { [weak self] in
      try? await Task.sleep(for: .nanoseconds(Int64(wait)))
      await self?.wake()
    }
  }

  private func draw(_ drawing: Drawing) {
    let drawn = renderer?.draw(drawing.picture) { [weak self] presented in
      drawing.shown(presented)
      // Unstructured: Metal says the picture reached the screen on its own thread; the newest that waited is drawn
      // on this actor.
      Task { await self?.reachedScreen(presented) }
    }
    if drawn != true {
      pacing.notDrawn()
    }
  }

  private func reachedScreen(_ landed: UInt64) {
    if let next = pacing.presented(at: HostTime.now(), landed: landed) {
      draw(next)
    }
  }
}
