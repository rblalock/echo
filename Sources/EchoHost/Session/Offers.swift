import EchoLink
import EchoWire
import Foundation
import Synchronization

/// What a session offers its viewer of the files and pictures copied on this Mac, or dragged out of the picture, and
/// the fetches that take it: one offer stands at a time, a newer one taking its place, and each is good for one fetch,
/// however that ends. A fetch is sent as any transfer is, at the session's side pace, its bytes counted in the
/// picture's link estimate, and stops once the viewer may no longer control this Mac or the screen locks. A copy
/// refused or stopped for that is offered again at the next let go, unless something newer was copied since. A fetch of
/// a copy whose stream ends before its last word is held, as ``HeldTransfers`` keeps it, for the viewer to take up on a
/// later stream; a drag is never taken up, as the place it was dropped on stops waiting.
actor Offers {
  /// How a stream of files leaving begins: with a fetch, or resuming one.
  enum Opening: Sendable {
    /// A fetch of the offer standing.
    case fetch(FileFetch)
    /// A fetch the link cut, taken up.
    case resume(FileResume)
  }

  // What stands: a copy, walked as it was offered, or a drag, walked only once it is fetched, so its offer goes out
  // as the pointer leaves the picture.
  private enum Standing {
    case copied(Offered)
    case dragged([URL])
  }

  // How long the viewer is given to end its side once a transfer is over: what it may still have to read is at most
  // the credit window, 256 KiB, which the slowest pace, 64 KB/s, sends in 4 s.
  private static let lingering = Duration.seconds(10)

  private let viewer: KeyHash
  private let keeper: HeldTransfers<Offered>
  private let pacing: SidePacing
  private let gate: InputGate
  private let sideSent: @Sendable (_ bytes: Int, _ at: UInt64) -> Void
  private let wait: @Sendable (Duration) async throws -> Void
  private let pause: @Sendable (Duration) async throws -> Void
  private let again: @Sendable () async -> Void
  private let files: FileSource
  private var count: UInt32 = 0
  private var standing: (id: UInt32, offer: Standing)?

  /// Creates a session's offers, none yet.
  ///
  /// - Parameters:
  ///   - viewer: The viewer's key, which what is held goes by.
  ///   - keeper: What this Mac keeps of fetches whose link was cut, across sessions.
  ///   - pacing: The session's side pace.
  ///   - gate: Whether the viewer may control this Mac now, and whether it is locked.
  ///   - sideSent: Told the bytes of each message a fetch put on the link, and when, for the picture's link estimate.
  ///   - wait: Waits between pieces at the pace; the clock's sleep outside tests.
  ///   - pause: Waits for the viewer to end its side once a transfer is over; the clock's sleep outside tests.
  ///   - again: Hands the copy last offered back to the clipboard, to be offered again at the next look.
  ///   - files: Where dragged files are read; the disk outside tests.
  init(
    viewer: KeyHash,
    keeper: HeldTransfers<Offered>,
    pacing: SidePacing,
    gate: InputGate,
    sideSent: @escaping @Sendable (_ bytes: Int, _ at: UInt64) -> Void,
    wait: @escaping @Sendable (Duration) async throws -> Void,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    again: @escaping @Sendable () async -> Void,
    files: FileSource
  ) {
    self.viewer = viewer
    self.keeper = keeper
    self.pacing = pacing
    self.gate = gate
    self.sideSent = sideSent
    self.wait = wait
    self.pause = pause
    self.again = again
    self.files = files
  }

  /// Makes a copy the offer standing, in place of any before it.
  ///
  /// - Parameter offered: The copy, walked.
  /// - Returns: The message that offers it to the viewer.
  func stand(_ offered: Offered) -> FilesOffered? {
    standing = nil
    count += 1
    guard let message = offered.message(count) else {
      return nil
    }
    standing = (count, .copied(offered))
    return message
  }

  /// Makes a drag the offer standing, in place of any before it: each item by the name and the kind its walk will
  /// send it as, a folder for anything that walks as one, an app or a package among them, as a link at the top is
  /// followed.
  ///
  /// - Parameter urls: The files at the top of the drag.
  /// - Returns: The message that offers it to the viewer; nil, with nothing standing, when an item isn't a file or a
  ///   folder that can be looked at, or has no name that may be sent.
  func stand(drag urls: [URL]) -> DragOffered? {
    standing = nil
    count += 1
    guard let names = FileWalk.names(of: urls) else {
      return nil
    }
    var items: [DragItem] = []
    for (url, name) in zip(urls, names) {
      let kind: DragItem.Kind
      switch files.look(url.resolvingSymlinksInPath()) {
      case .file: kind = .file
      case .folder: kind = .folder
      case .link, .other, nil: return nil
      }
      guard let item = DragItem(kind, named: name) else {
        return nil
      }
      items.append(item)
    }
    guard let message = DragOffered(id: count, items: items) else {
      return nil
    }
    standing = (count, .dragged(urls))
    return message
  }

  /// Withdraws the offer standing, as something newer was copied.
  func withdraw() {
    standing = nil
  }

  /// Serves each fetch the viewer opens or resumes, one at a time, until the session stops taking them.
  ///
  /// - Parameters:
  ///   - openings: Each fetch or resume, on its stream.
  ///   - sent: Told the first item's name and how many items were at the top once copied or dragged files landed, for
  ///     the banner; a picture only changes the clipboard there, and says nothing.
  func serve(
    _ openings: AsyncStream<(SideStream<FileMessage>, Opening)>,
    sent: @escaping @Sendable (String, Int) async -> Void
  ) async {
    for await (stream, opening) in openings {
      switch opening {
      case .fetch(let fetch):
        // A new fetch from the viewer drops what it left; only a copy is kept to take up.
        let ticket = await keeper.begin(viewer)
        let cut = await serve(fetch, on: stream, sent: sent)
        await keeper.end(ticket, keeping: cut?.held.purpose == .dragged ? nil : cut)
      case .resume(let resume):
        await self.resume(resume, on: stream, sent: sent)
      }
      await stream.end()
    }
  }

  // Sends what the fetch names; what was sent and the offer it went as when its stream ended before its last word.
  private func serve(
    _ fetch: FileFetch,
    on stream: SideStream<FileMessage>,
    sent: @Sendable (String, Int) async -> Void
  ) async -> (held: Offered, offer: FileOffer)? {
    let refusal = OfferGate.refusal(
      for: fetch,
      standing: standing?.id,
      mayControl: gate.isAllowed,
      locked: gate.isLocked
    )
    let taken = fetch.id == standing?.id ? standing?.offer : nil
    if taken != nil {
      standing = nil
    }
    guard refusal == nil, let taken else {
      Log.files.notice("A fetch was refused: \(String(describing: refusal ?? .gone), privacy: .public)")
      try? await stream.send(.refuse(refusal ?? .gone))
      // A copy standing, refused for the lock or for control: offered again once it may be.
      if case .copied = taken {
        await again()
      }
      return nil
    }
    guard let offered = walked(taken), let offer = offered.offer else {
      Log.files.notice("A dragged item couldn't be read, or was more than a transfer carries")
      try? await stream.send(.failed(.couldntRead))
      return nil
    }
    let end = await send(offered, on: stream) { pace, lingering, progress in
      await FileSending.send(
        offered.walk,
        as: offer,
        on: stream,
        source: offered.source,
        pace: pace,
        cancelling: { _ in },
        lingering: lingering,
        progress: progress
      )
    }
    await ended(offered, end, sent: sent)
    return end == .cut ? (offered, offer) : nil
  }

  // What stands, walked: a copy as it was, a drag now; nil for a drag that can't all be looked at, or is more than a
  // transfer carries.
  private func walked(_ standing: Standing) -> Offered? {
    switch standing {
    case .copied(let offered):
      return offered
    case .dragged(let urls):
      return Offered.walked(urls, as: .dragged, files: files)
    }
  }

  // Takes up the fetch held for this viewer that began with the resume's offer, only while the viewer may control this
  // Mac and the screen isn't locked; refused for that, the copy is offered again once it may be, as a fetch's is.
  private func resume(
    _ resume: FileResume,
    on stream: SideStream<FileMessage>,
    sent: @Sendable (String, Int) async -> Void
  ) async {
    guard let (offered, ticket) = await keeper.take(viewer, offer: resume.offer) else {
      Log.files.notice("A resume was refused: nothing is held")
      try? await stream.send(.refuse(.gone))
      return
    }
    if let refusal = OfferGate.refusal(mayControl: gate.isAllowed, locked: gate.isLocked) {
      Log.files.notice("A resume was refused: \(String(describing: refusal), privacy: .public)")
      try? await stream.send(.refuse(refusal))
      await keeper.end(ticket, keeping: nil)
      await again()
      return
    }
    Log.files.notice("A fetch resumed")
    let end = await send(offered, on: stream) { pace, lingering, progress in
      await FileSending.resume(
        offered.walk,
        as: resume,
        on: stream,
        source: offered.source,
        pace: pace,
        cancelling: { _ in },
        lingering: lingering,
        progress: progress
      )
    }
    await ended(offered, end, sent: sent)
    await keeper.end(ticket, keeping: end == .cut ? (offered, resume.offer) : nil)
  }

  // What became of a fetch: landed, the banner names the files that went; a copy stopped here as the screen locked or
  // control went is offered again once it may be. What the viewer refused or cancelled isn't offered again, a drag
  // never is, and a copy cut short is held.
  private func ended(_ offered: Offered, _ end: FileEnd, sent: @Sendable (String, Int) async -> Void) async {
    guard case .landed = end else {
      let stopped = !OfferGate.offers(mayControl: gate.isAllowed, locked: gate.isLocked)
      if end == .failed(.cancelled), stopped, offered.purpose != .dragged {
        await again()
      }
      return
    }
    if offered.purpose != .pastedPicture, let first = offered.walk.roots.first {
      await sent(first, offered.walk.roots.count)
    }
  }

  // Sends what was offered, from its start or taken up, at the side pace, each message's bytes told to the picture as
  // they leave.
  private func send(
    _ offered: Offered,
    on stream: SideStream<FileMessage>,
    sending: (
      _ pace: FileSending.Pace,
      _ lingering: @escaping @Sendable () async -> Void,
      _ progress: @escaping @Sendable (UInt64) -> Void
    ) async -> FileEnd
  ) async -> FileEnd {
    let (pause, sideSent, gate) = (pause, sideSent, gate)
    var pace = pacing.begin(pause: wait) { !OfferGate.offers(mayControl: gate.isAllowed, locked: gate.isLocked) }
    let paced = pace.sent
    pace.sent = { bytes in
      sideSent(bytes, HostTime.now())
      return paced(bytes)
    }
    // The bytes of files handed to the link, and when sending was over, for the log line.
    let tally = Mutex((handed: UInt64(0), over: ContinuousClock.Instant?.none))
    let end = await sending(
      pace,
      {
        tally.withLock { $0.over = .now }
        try? await pause(Self.lingering)
      },
      { handed in tally.withLock { $0.handed = handed } }
    )
    let (handed, over) = tally.withLock { ($0.handed, $0.over ?? .now) }
    pacing.ended(end, handed: handed, of: offered.walk.bytes, over: over)
    return end
  }
}
