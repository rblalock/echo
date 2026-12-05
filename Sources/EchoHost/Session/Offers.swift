import EchoLink
import EchoWire
import Foundation
import Synchronization

/// What a session offers its viewer of the files and pictures copied on this Mac, and the fetches that take it: one
/// offer stands at a time, a newer copy taking its place, and each is good for one fetch, however that ends. A fetch is
/// sent as any transfer is, at the session's side pace, its bytes counted in the picture's link estimate, and stops
/// once the viewer may no longer control this Mac or the screen locks. A copy refused or stopped for that is offered
/// again at the next let go, unless something newer was copied since.
actor Offers {
  // How long the viewer is given to end its side once a transfer is over: what it may still have to read is at most
  // the credit window, 256 KiB, which the slowest pace, 64 KB/s, sends in 4 s.
  private static let lingering = Duration.seconds(10)

  private let pacing: SidePacing
  private let gate: InputGate
  private let sideSent: @Sendable (_ bytes: Int, _ at: UInt64) -> Void
  private let wait: @Sendable (Duration) async throws -> Void
  private let pause: @Sendable (Duration) async throws -> Void
  private let again: @Sendable () async -> Void
  private var count: UInt32 = 0
  private var standing: (id: UInt32, offered: Offered)?

  /// Creates a session's offers, none yet.
  ///
  /// - Parameters:
  ///   - pacing: The session's side pace.
  ///   - gate: Whether the viewer may control this Mac now, and whether it is locked.
  ///   - sideSent: Told the bytes of each message a fetch put on the link, and when, for the picture's link estimate.
  ///   - wait: Waits between pieces at the pace; the clock's sleep outside tests.
  ///   - pause: Waits for the viewer to end its side once a transfer is over; the clock's sleep outside tests.
  ///   - again: Hands the copy last offered back to the clipboard, to be offered again at the next look.
  init(
    pacing: SidePacing,
    gate: InputGate,
    sideSent: @escaping @Sendable (_ bytes: Int, _ at: UInt64) -> Void,
    wait: @escaping @Sendable (Duration) async throws -> Void,
    pause: @escaping @Sendable (Duration) async throws -> Void,
    again: @escaping @Sendable () async -> Void
  ) {
    self.pacing = pacing
    self.gate = gate
    self.sideSent = sideSent
    self.wait = wait
    self.pause = pause
    self.again = again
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
    standing = (count, offered)
    return message
  }

  /// Withdraws the offer standing, as something newer was copied.
  func withdraw() {
    standing = nil
  }

  /// Serves each fetch the viewer opens, one at a time, until the session stops taking them.
  ///
  /// - Parameters:
  ///   - fetches: Each fetch, on its stream.
  ///   - sent: Told the first item's name and how many items were at the top once copied files landed, for the banner;
  ///     a picture only changes the clipboard there, and says nothing.
  func serve(
    _ fetches: AsyncStream<(SideStream<FileMessage>, FileFetch)>,
    sent: @escaping @Sendable (String, Int) async -> Void
  ) async {
    for await (stream, fetch) in fetches {
      await serve(fetch, on: stream, sent: sent)
      await stream.end()
    }
  }

  private func serve(
    _ fetch: FileFetch,
    on stream: SideStream<FileMessage>,
    sent: @Sendable (String, Int) async -> Void
  ) async {
    let refusal = OfferGate.refusal(
      for: fetch,
      standing: standing?.id,
      mayControl: gate.isAllowed,
      locked: gate.isLocked
    )
    let taken = fetch.id == standing?.id ? standing?.offered : nil
    if taken != nil {
      standing = nil
    }
    guard refusal == nil, let offered = taken, let offer = offered.offer else {
      Log.files.notice("A fetch was refused: \(String(describing: refusal ?? .gone), privacy: .public)")
      try? await stream.send(.refuse(refusal ?? .gone))
      // The offer standing, refused for the lock or for control: offered again once it may be.
      if taken != nil {
        await again()
      }
      return
    }
    let end = await send(offered, as: offer, on: stream)
    guard case .landed = end else {
      // Stopped here as the screen locked or control went: offered again once it may be. What the viewer refused or
      // cancelled isn't offered again, and a link that dropped ends the session and its copies with it.
      if end == .failed(.cancelled), !OfferGate.offers(mayControl: gate.isAllowed, locked: gate.isLocked) {
        await again()
      }
      return
    }
    if offered.purpose == .pastedFiles, let first = offered.walk.roots.first {
      await sent(first, offered.walk.roots.count)
    }
  }

  // Sends what was offered, at the side pace, each message's bytes told to the picture as they leave.
  private func send(_ offered: Offered, as offer: FileOffer, on stream: SideStream<FileMessage>) async -> FileEnd {
    let (pause, sideSent, gate) = (pause, sideSent, gate)
    var pace = pacing.begin(pause: wait) { !OfferGate.offers(mayControl: gate.isAllowed, locked: gate.isLocked) }
    let paced = pace.sent
    pace.sent = { bytes in
      sideSent(bytes, HostTime.now())
      return paced(bytes)
    }
    // The bytes of files handed to the link, and when sending was over, for the log line.
    let tally = Mutex((handed: UInt64(0), over: ContinuousClock.Instant?.none))
    let end = await FileSending.send(
      offered.walk,
      as: offer,
      on: stream,
      source: offered.source,
      pace: pace,
      cancelling: { _ in },
      lingering: {
        tally.withLock { $0.over = .now }
        try? await pause(Self.lingering)
      },
      progress: { handed in tally.withLock { $0.handed = handed } }
    )
    let (handed, over) = tally.withLock { ($0.handed, $0.over ?? .now) }
    pacing.ended(end, handed: handed, of: offered.walk.bytes, over: over)
    return end
  }
}
