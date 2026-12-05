import CoreVideo
import Dispatch
import EchoLink
import EchoWire
import ScreenCaptureKit
import Synchronization

/// This Mac's picture, from the screen to encoded frames. Capture, conversion and the start of each encode run on the
/// capture queue, which is this actor's executor and the queue ScreenCaptureKit delivers on. ``FrameSchedule``
/// decides what goes and at what quality; this actor only does it.
actor Picture {
  // Unchecked: a captured or converted buffer is never written after it is handed on, and it only moves between this
  // actor and the capture queue, which are the same thread.
  private struct Held: @unchecked Sendable {
    let picture: CVPixelBuffer
    let at: UInt64
    let changed: ChangedArea
  }

  private enum Event {
    case acknowledged(FrameAck, at: UInt64)
    case probed(UInt64, oneWay: UInt64, at: UInt64)
    case dropped(UInt32)
    case blocked(at: UInt64)
    case sideSent(Int, at: UInt64)
    case keyFrame(UInt32)
  }

  // Encoder failures in a row before it is made again: one can be a busy moment, three means the session broke.
  private static let failuresBeforeRestart = 3
  // How soon a picture that couldn't be converted is tried again: about three frames at 60 Hz, as a conversion fails
  // only while its buffer pool is spent, which frees as the frames before it go. Not measured; a guess on that basis.
  private static let retryAfter: UInt64 = 50_000_000
  // Tries at leaving out a window showing another Mac before the picture stops: one retry covers a stream busy with a
  // change already under way; more would only keep another Mac's screen on longer.
  private static let filterTries = 2

  // The ends the session using the picture reads its frames and the problems it is told about from: new ones for each
  // session it is handed over to warm.
  private let outputs = Mutex<
    (frames: AsyncStream<EncodedFrame>.Continuation, notices: AsyncStream<Notice>.Continuation)?
  >(nil)
  private let events: AsyncStream<Event>
  private let send: AsyncStream<Event>.Continuation
  private let queue = DispatchSerialQueue(label: "dev.theiskaa.echo.capture", qos: .userInteractive)
  private var listening: Task<Void, Never>?
  private var stream: ScreenStream?
  // Which capture stream is the picture's: a new one at each start, and none after a halt. A resize keeps the stream
  // and changes only `generation`, which is what the viewer sees, so what is left out stays left out throughout.
  private var streamNumber: UInt32 = 0
  private var display: SCDisplay?
  private let hidden: HiddenWindows
  private let showingPointer: Bool
  private var watching: UInt64?
  // Once finished, for good: a viewport that comes in after Stop never starts the picture again.
  private var finished = false
  // While `start` waits for its stream: a filter change then is applied by `start`, once the stream runs.
  private var starting = false
  // Kept for a new session since an encode was still out: until a key frame comes, what it brings is of the picture
  // before and goes nowhere, as the new viewer couldn't decode it.
  private var awaitingKey = false
  // A filter update running, and whether one is owed: the set changed since it was read, or applying it failed while
  // the stream changed.
  private var updating = false
  private var dirty = false
  private var converter: PixelConverter?
  private var encoder: FrameEncoder?
  private var size: StreamSize?
  private var schedule = FrameSchedule(pixels: 0)
  private var tally = PictureTally()
  // The viewport the stream was last made for: the same one again is the viewer asking for the picture again.
  private var shown: Viewport?
  private var newest: Held?
  private var retry: Held?
  private var last: Held?
  private var wake: (at: UInt64, task: Task<Void, Never>)?
  private var ids: UInt32 = 0
  private var generation: UInt32 = 0
  private var failures = 0

  // Unsafe: the queue lives as long as this actor, which holds it.
  nonisolated var unownedExecutor: UnownedSerialExecutor {
    unsafe queue.asUnownedSerialExecutor()
  }

  init(hiding hidden: HiddenWindows, showingPointer: Bool) {
    self.hidden = hidden
    self.showingPointer = showingPointer
    (events, send) = AsyncStream.makeStream()
  }

  /// Ends for the session that uses the picture from now: its first, or the one a kept picture goes to.
  ///
  /// - Returns: Encoded frames, in order, and problems the viewer is told about.
  nonisolated func attach() -> (frames: AsyncStream<EncodedFrame>, notices: AsyncStream<Notice>) {
    let (frames, output) = AsyncStream<EncodedFrame>.makeStream()
    let (notices, notify) = AsyncStream<Notice>.makeStream()
    let last = outputs.withLock { outputs in
      defer { outputs = (output, notify) }
      return outputs
    }
    last?.frames.finish()
    last?.notices.finish()
    return (frames, notices)
  }

  /// Keeps the running picture for the same viewer's next session: the last session's ends finish and nothing more is
  /// encoded, though capture goes on, until that session says what it shows.
  func hold() {
    schedule.linkChanged()
    awaitingKey = true
    let last = outputs.withLock { $0.take() }
    last?.frames.finish()
    last?.notices.finish()
  }

  /// The viewer received a frame, at host time `at`.
  ///
  /// - Parameters:
  ///   - ack: Its acknowledgement.
  ///   - at: When the acknowledgement arrived.
  nonisolated func acknowledge(_ ack: FrameAck, at: UInt64) {
    send.yield(.acknowledged(ack, at: at))
  }

  /// One of this Mac's clock probes came back, which times the path to the viewer.
  ///
  /// - Parameters:
  ///   - roundTrip: Its round trip, less the time the viewer held it.
  ///   - oneWay: From when it left, on this Mac's clock, to when it arrived, on the viewer's.
  ///   - at: When it came back, in host time.
  nonisolated func probed(_ roundTrip: UInt64, oneWay: UInt64, at: UInt64) {
    send.yield(.probed(roundTrip, oneWay: oneWay, at: at))
  }

  /// A frame never left.
  ///
  /// - Parameter id: Its ID.
  nonisolated func dropped(_ id: UInt32) {
    send.yield(.dropped(id))
  }

  /// The link took a frame only after a wait: its own queue is full, so the rate comes down at once.
  ///
  /// - Parameter at: When, in host time.
  nonisolated func blocked(at: UInt64) {
    send.yield(.blocked(at: at))
  }

  /// Side bytes left on the link beside the frames, which it counts in what the link delivers.
  ///
  /// - Parameters:
  ///   - bytes: How many.
  ///   - at: When they left, in host time.
  nonisolated func sideSent(_ bytes: Int, at: UInt64) {
    send.yield(.sideSent(bytes, at: at))
  }

  /// Starts the picture for what the viewer shows, replacing a running one; its first frame is a key frame.
  ///
  /// - Parameter viewport: The display the viewer shows, and how many pixels it shows it in.
  /// - Returns: The new stream.
  /// - Throws: ``HostError`` when it can't start.
  func start(for viewport: Viewport) async throws(HostError) -> StreamStarted {
    guard !finished else {
      throw .captureFailed
    }
    listen()
    schedule.viewerShows()
    if let resized = await resize(for: viewport) {
      return resized
    }
    // Everything of the old stream goes before the first wait, so nothing that arrives meanwhile acts on it.
    halt()
    await stopStream()
    // Finished while waiting, at this or any later wait: nothing starts, and no watcher outlives the picture.
    guard !finished else {
      throw .captureFailed
    }
    watchHidden()
    let hiding = hidden.numbers
    let screen = try await Screen.current(hiding: hiding)
    guard !finished, let display = screen.display(viewport.display) else {
      throw .captureFailed
    }
    let size = StreamSize(display: Screen.pixels(of: display), viewport: (Int(viewport.width), Int(viewport.height)))
    let current = streamNumber
    guard let converter = PixelConverter(width: size.width, height: size.height),
      let encoder = FrameEncoder(width: size.width, height: size.height),
      let stream = ScreenStream(
        display: display,
        hiding: screen.hidden,
        showingPointer: showingPointer,
        size: size,
        queue: queue,
        deliver: { [weak self] picture, at, changed in self?.deliver(picture, at, changed, of: current) },
        stopped: { [weak self] reason in
          // Unstructured: macOS reports a stop on its own thread; the picture halts on this actor, for this stream
          // only.
          Task { await self?.streamStopped(reason, of: current) }
        }
      )
    else {
      throw .captureFailed
    }
    schedule.restart(pixels: size.width * size.height)
    self.converter = converter
    self.size = size
    self.stream = stream
    self.display = display
    failures = 0
    starting = true
    let started = await Result { () async throws(HostError) in try await stream.start() }
    starting = false
    // Failed, finished meanwhile, or given up by a filter that couldn't be set: this start's own stream stops and
    // goes, as the picture may no longer hold it, and no picture is reported.
    guard case .success = started, !finished, self.stream === stream else {
      if self.stream === stream {
        self.stream = nil
        self.display = nil
        halt()
      }
      await stream.stop()
      try started.get()
      throw .captureFailed
    }
    // Any filter update owed is applied before a frame can go; captures that came meanwhile go once it is.
    guard let started = await settled(stream, hiding: hiding, on: display, size: size), self.stream === stream else {
      throw .captureFailed
    }
    self.encoder = encoder
    shown = viewport
    proceed()
    return started
  }

  // The same display at another size: the running stream changes size in place, so the picture doesn't stop while a
  // new one starts. Its frames start over as a new generation, with a key frame at the new size. The new size is set
  // before the stream changes, so a picture at it that comes meanwhile is kept and one at the old size is dropped.
  // Nil when it can't, and a whole new stream starts instead.
  private func resize(for viewport: Viewport) async -> StreamStarted? {
    guard let stream, let display, display.displayID == viewport.display, !starting else {
      return nil
    }
    let hiding = hidden.numbers
    let size = StreamSize(display: Screen.pixels(of: display), viewport: (Int(viewport.width), Int(viewport.height)))
    // The same size goes on as it is, rather than a new encoder starting coarse; only the very same viewport again,
    // as when the viewer asks for the picture again, asks for a key frame.
    if self.size == size, encoder != nil {
      if viewport == shown {
        schedule.requestKeyFrame()
      }
      shown = viewport
      proceed()
      return started(on: display, size: size)
    }
    guard let converter = PixelConverter(width: size.width, height: size.height),
      let encoder = FrameEncoder(width: size.width, height: size.height)
    else {
      return nil
    }
    forgetFrames()
    schedule.restart(pixels: size.width * size.height)
    self.converter = converter
    self.size = size
    starting = true
    let resized = await stream.resize(to: size)
    starting = false
    guard resized, !finished, self.stream === stream else {
      return nil
    }
    // Any filter update owed is applied before a frame can go.
    guard let started = await settled(stream, hiding: hiding, on: display, size: size), self.stream === stream else {
      return nil
    }
    self.encoder = encoder
    failures = 0
    shown = viewport
    proceed()
    return started
  }

  // A stream started or resized: a window that opened or closed meanwhile, or an update that failed while the stream
  // changed, is left out, or let back, now; if that fails the stream is gone, and so is the picture, and there is
  // nothing to report.
  private func settled(
    _ stream: ScreenStream,
    hiding: Set<CGWindowID>,
    on display: SCDisplay,
    size: StreamSize
  ) async -> StreamStarted? {
    if dirty || hidden.numbers != hiding {
      await hiddenChanged()
      guard self.stream === stream else {
        return nil
      }
    }
    return started(on: display, size: size)
  }

  // What the viewer is told of the stream now running.
  private func started(on display: SCDisplay, size: StreamSize) -> StreamStarted {
    StreamStarted(
      generation: generation,
      display: display.displayID,
      width: UInt32(size.width),
      height: UInt32(size.height)
    )
  }

  /// Stops capturing and ends `frames` and `notices`; an encode still out is then of no stream and goes nowhere.
  func finish() async {
    finished = true
    if let watching {
      hidden.unwatch(watching)
    }
    watching = nil
    halt()
    await stopStream()
    send.finish()
    let last = outputs.withLock { $0.take() }
    last?.frames.finish()
    last?.notices.finish()
  }

  /// The next frame of this stream decodes alone. Handed over without waiting, as acknowledgements are, so the
  /// control lane's reader never waits on the capture queue.
  ///
  /// - Parameter generation: The stream the viewer asks about; a request about an older one is ignored.
  nonisolated func keyFrame(for generation: UInt32) {
    send.yield(.keyFrame(generation))
  }

  // A window opening or closing that shows another Mac's screen changes what the picture leaves out at once.
  private func watchHidden() {
    guard watching == nil else {
      return
    }
    watching = hidden.watch { [weak self] in
      // Unstructured: the change comes from the app's thread; the filter is updated on this actor, in order of
      // arrival, and a picture that finished meanwhile ignores it.
      Task { await self?.hiddenChanged() }
    }
  }

  // One update at a time: a change while one runs marks the set dirty, and the running one applies the newest set
  // before it stops, so an older set never lands last. A start under way checks the set itself once its stream runs,
  // and an update for a stream that was replaced meanwhile goes no further.
  private func hiddenChanged() async {
    dirty = true
    guard !updating, !starting else {
      return
    }
    updating = true
    defer { updating = false }
    while dirty {
      dirty = false
      guard await applyHidden() else {
        // Not applied: still owed while there is a stream, so a start or resize under way applies it as it settles,
        // and a window to be left out is never left in by a failure that came at the wrong moment.
        dirty = stream != nil
        return
      }
    }
  }

  // Tried twice; a picture that can't leave out another Mac's screen stops rather than show it. False when it
  // stopped, or the stream changed meanwhile.
  private func applyHidden() async -> Bool {
    let number = streamNumber
    for _ in 0..<Self.filterTries {
      guard let stream, let display, number == streamNumber, !starting else {
        return false
      }
      let screen = try? await Screen.current(hiding: hidden.numbers)
      guard number == streamNumber, self.stream === stream else {
        return false
      }
      if let screen, await stream.hide(screen.hidden, on: display) {
        return true
      }
    }
    guard number == streamNumber else {
      return false
    }
    Log.picture.error("The picture couldn't leave out a window showing another Mac, so it stopped")
    halt()
    notify(.pictureFailed)
    await stopStream()
    return false
  }

  // macOS stopped a stream: if it is still the picture's, the picture halts and says why; an older one's stop says
  // nothing over the picture that replaced it.
  private func streamStopped(_ reason: HostError, of stream: UInt32) async {
    guard stream == streamNumber else {
      return
    }
    halt()
    notify(reason == .screenRecordingOff ? .screenRecordingOff : .pictureFailed)
    await stopStream()
  }

  // Nothing more goes out from what was captured: no sharpening step of the last picture, no encode still due, as
  // it may hold what the picture had to leave out.
  private func halt() {
    streamNumber &+= 1
    forgetFrames()
  }

  // A new generation: nothing captured, waiting, due or being encoded for the old one goes out.
  private func forgetFrames() {
    generation &+= 1
    schedule.restart(pixels: 0)
    encoder = nil
    converter = nil
    newest = nil
    retry = nil
    last = nil
    wake?.task.cancel()
    wake = nil
  }

  private func listen() {
    guard listening == nil else {
      return
    }
    let events = events
    // Unstructured: acknowledgements arrive on the input lane's reader, which never waits on the capture queue; this
    // task hands them over in order, until `finish()` ends the stream.
    listening = Task { [weak self] in
      for await event in events {
        await self?.handle(event)
      }
    }
  }

  private func stopStream() async {
    let stream = stream
    self.stream = nil
    await stop(stream)
  }

  private func stop(_ stream: ScreenStream?) async {
    await stream?.stop()
  }

  private func handle(_ event: Event) {
    switch event {
    case .acknowledged(let ack, let at):
      // Each stall is logged as it ends, with how long the viewer acknowledged nothing: read beside the viewer's log of
      // the same moment, it says whether the link or the viewer went quiet.
      if let since = schedule.acknowledged(ack.id, received: ack.received, at: at), at >= since {
        let length = (at - since) / 1_000_000
        Log.picture.notice("Stalled for \(length, privacy: .public) ms after a second with nothing acknowledged")
      }
    case .probed(let roundTrip, let oneWay, let at):
      schedule.probed(roundTrip, oneWay: oneWay, at: at)
    case .dropped(let id):
      schedule.dropped(id)
    case .blocked(let at):
      schedule.blocked(at: at)
    case .sideSent(let bytes, let at):
      schedule.sideSent(bytes, at: at)
    case .keyFrame(let generation):
      guard generation == self.generation else {
        return
      }
      schedule.requestKeyFrame()
    }
    proceed()
  }

  // ScreenCaptureKit calls this on the capture queue, which is this actor's executor. A late sample from a stream
  // being replaced is dropped, so it never goes out as the new display's first picture.
  private nonisolated func deliver(_ picture: CVPixelBuffer, _ at: UInt64, _ changed: ChangedArea, of stream: UInt32) {
    let held = Held(picture: picture, at: at, changed: changed)
    let width = CVPixelBufferGetWidth(picture)
    let height = CVPixelBufferGetHeight(picture)
    assumeIsolated { owner in
      // A late picture of a replaced stream, or of this one before a resize, never goes out at the wrong size.
      guard owner.streamNumber == stream, owner.size?.width == width, owner.size?.height == height else {
        return
      }
      owner.arrived(held)
    }
  }

  private func arrived(_ held: Held) {
    // A sample that changed nothing is not a new picture: it neither goes nor restarts the wait to sharpen.
    guard held.changed.pixels > 0 || schedule.keyNext else {
      return
    }
    tally.captured()
    // A capture not yet sent is replaced by this one, and what changed in both counts once.
    let merged = newest.map { $0.changed.union(held.changed) } ?? held.changed
    let added = merged.pixels - (newest?.changed.pixels ?? 0)
    newest = Held(picture: held.picture, at: held.at, changed: merged)
    schedule.captured(changed: added, at: HostTime.now())
    proceed()
  }

  private func proceed() {
    // No encoder, no picture: halted, or between streams. Nothing is scheduled until a start makes one.
    guard encoder != nil else {
      return
    }
    let step = schedule.next(at: HostTime.now())
    switch step {
    case .new(let qp, let key):
      guard let encoder, let picture = takeNew() else {
        // What changed still has to go. A capture that couldn't be converted is tried again shortly, as a still screen
        // brings no new one; with none held, the next capture brings it, as a key frame goes even unchanged.
        let held = newest
        schedule.failed(step, changed: held?.changed.pixels ?? 0)
        if held != nil {
          arm(HostTime.now() + Self.retryAfter)
        }
        return
      }
      encode(picture, with: encoder, step: step, qp: qp, key: key)
    case .sharpen(let qp):
      guard let encoder, let last else {
        schedule.failed(step, changed: 0)
        return
      }
      encode(last, with: encoder, step: step, qp: qp, key: false)
    case .wait(let until):
      arm(until)
    }
  }

  // The newest capture, converted; else, when none came, the picture of an encode that failed, or the last picture
  // sent, for a key frame asked for while the screen is still. A capture that couldn't be converted is no picture:
  // the old one never goes in its place.
  private func takeNew() -> Held? {
    if let newest {
      guard let converter, let converted = converter.convert(newest.picture) else {
        return nil
      }
      self.newest = nil
      retry = nil
      return Held(picture: converted, at: newest.at, changed: newest.changed)
    }
    defer { retry = nil }
    return retry ?? last
  }

  private func encode(_ held: Held, with encoder: FrameEncoder, step: FrameSchedule.Step, qp: UInt8, key: Bool) {
    ids &+= 1
    let sharpening = step == .sharpen(qp: qp)
    let request = EncodeRequest(
      id: ids,
      generation: generation,
      capturedAt: held.at,
      qp: qp,
      key: key,
      sharpening: sharpening
    )
    let queue = queue
    let interval = Log.signposter.beginInterval("Encode", id: Log.signposter.makeSignpostID())
    let started = HostTime.now()
    encoder.encode(held.picture, as: request) { frame in
      Log.signposter.endInterval("Encode", interval)
      queue.async {
        self.assumeIsolated { $0.encoded(frame, request, held, step, started: started) }
      }
    }
  }

  private func encoded(
    _ frame: EncodedFrame?,
    _ request: EncodeRequest,
    _ held: Held,
    _ step: FrameSchedule.Step,
    started: UInt64
  ) {
    guard request.generation == generation else {
      return
    }
    guard let frame else {
      Log.picture.error("The encoder dropped a frame")
      if !request.sharpening, newest == nil {
        retry = held
      }
      schedule.failed(step, changed: held.changed.pixels)
      failures += 1
      if failures >= Self.failuresBeforeRestart {
        restartEncoder()
      }
      proceed()
      return
    }
    failures = 0
    // An encode begun before the picture was kept: of no use to the viewer it is now for, which has no frame before.
    if awaitingKey {
      guard frame.isKey else {
        schedule.failed(step, changed: 0)
        proceed()
        return
      }
      awaitingKey = false
    }
    if !request.sharpening {
      last = held
    }
    schedule.encoded(
      id: frame.id,
      bytes: frame.bytes,
      qp: frame.qp,
      changed: held.changed.pixels,
      sharpened: request.sharpening,
      key: frame.isKey,
      at: frame.encodedAt
    )
    let output = outputs.withLock { $0?.frames }
    output?.yield(frame)
    // The second before this frame first: after a still spell it may have ended long before this frame came.
    let size = self.size.map { "\($0.width)×\($0.height)" } ?? "-"
    let line = tally.line(
      at: frame.encodedAt,
      rate: schedule.linkRate,
      delivered: schedule.delivered,
      cuts: schedule.cuts,
      roundTrip: schedule.roundTrip,
      usual: schedule.usualRoundTrip,
      size: size
    )
    if let line {
      Log.picture.notice("Sent: \(line, privacy: .public)")
    }
    let encoding = frame.encodedAt > started ? frame.encodedAt - started : 0
    tally.sent(
      bytes: frame.bytes,
      qp: frame.qp,
      sharpening: request.sharpening,
      encoding: encoding,
      at: frame.encodedAt
    )
    proceed()
  }

  private func notify(_ notice: Notice) {
    let notify = outputs.withLock { $0?.notices }
    notify?.yield(notice)
  }

  // One timer, set to the schedule's next moment; an earlier moment replaces it.
  private func arm(_ until: UInt64?) {
    guard let until, wake.map({ until < $0.at }) ?? true else {
      return
    }
    wake?.task.cancel()
    // One reading of the clock: two could straddle `until` and underflow.
    let now = HostTime.now()
    let delay = until > now ? until - now : 0
    // Unstructured: wakes the schedule when nothing else will, such as when a still picture is due to be sharpened;
    // a sooner moment or a new stream cancels it.
    let task = Task {
      // Checked again on this actor: a timer replaced after its sleep ended must not clear its replacement.
      guard (try? await Task.sleep(nanoseconds: delay)) != nil, !Task.isCancelled else {
        return
      }
      self.woke()
    }
    wake = (until, task)
  }

  private func woke() {
    wake = nil
    proceed()
  }

  private func restartEncoder() {
    Log.picture.error("The encoder failed \(self.failures) times in a row; making a new one")
    failures = 0
    schedule.requestKeyFrame()
    guard let size, let encoder = FrameEncoder(width: size.width, height: size.height) else {
      // No picture without an encoder: halted at once, so samples still arriving go nowhere, and the stream stops,
      // as on every other way a picture fails. A new viewport from the viewer starts it again.
      Log.picture.error("A new encoder couldn't be made; the picture stops")
      halt()
      notify(.pictureFailed)
      // Taken now, so a start that is under way keeps the stream it is making.
      let stream = stream
      self.stream = nil
      // Unstructured: this runs inside an encode's callback, which can't wait; the stop follows on this actor.
      Task { await self.stop(stream) }
      return
    }
    self.encoder = encoder
  }
}
