import EchoLink
import EchoWire
import Foundation

/// Files the viewer drops on this Mac, or pastes, one transfer at a time, a later one waiting its turn: each offer
/// checked by ``DropGate``, the files received into a folder of Echo's own and kept once whole, a pasted picture into
/// memory; then dropped files put where the viewer let them go, as ``Placement`` says, and pasted ones on the
/// clipboard, and the viewer told what became of them.
enum Arrivals {
  /// Takes each transfer the viewer offers until the session stops taking them.
  ///
  /// - Parameters:
  ///   - offers: Each offer, on its stream.
  ///   - landing: Where files arrive and go.
  ///   - posting: This Mac's input, which posts the drop in turn with the viewer's.
  ///   - gate: Whether the viewer may control this Mac now, and whether it is locked.
  ///   - arrived: Told the first item's name as it landed, and how many items were at the top, for the banner.
  static func take(
    _ offers: AsyncStream<(SideStream<FileMessage>, FileOffer)>,
    landing: Landing,
    posting: Posting,
    gate: InputGate,
    arrived: @escaping @Sendable (String, Int) async -> Void
  ) async {
    for await (stream, offer) in offers {
      await take(offer, on: stream, landing: landing, posting: posting, gate: gate, arrived: arrived)
      await stream.end()
    }
  }

  private static func take(
    _ offer: FileOffer,
    on stream: SideStream<FileMessage>,
    landing: Landing,
    posting: Posting,
    gate: InputGate,
    arrived: @Sendable (String, Int) async -> Void
  ) async {
    // A picture is held in memory: no folder is made for it, and the disk's room isn't its limit.
    let room = offer.purpose == .pastedPicture ? nil : landing.folder.room()
    if let refusal = DropGate.refusal(for: offer, mayDrop: gate.isAllowed, locked: gate.isLocked, room: room) {
      Log.files.notice("A transfer was refused: \(String(describing: refusal), privacy: .public)")
      try? await stream.send(.refuse(refusal))
      return
    }
    switch offer.purpose {
    case .dropped:
      await drop(offer, on: stream, landing: landing, posting: posting, gate: gate, arrived: arrived)
    case .pastedFiles, .pastedPicture:
      await paste(offer, on: stream, landing: landing, posting: posting, gate: gate, arrived: arrived)
    }
  }

  private static func drop(
    _ offer: FileOffer,
    on stream: SideStream<FileMessage>,
    landing: Landing,
    posting: Posting,
    gate: InputGate,
    arrived: @Sendable (String, Int) async -> Void
  ) async {
    // What is under the point now, as the person let go there, before the bytes take their time.
    let point = await posting.point(offer.x, offer.y)
    let spot = point.map(landing.spot)
    guard let arrival = landing.folder.arrival() else {
      try? await stream.send(.refuse(.cantUseFolder))
      return
    }
    do {
      try await stream.send(.accept)
    } catch {
      arrival.store.discard()
      return
    }
    Log.files.notice("A transfer began: \(offer.items, privacy: .public) items, \(offer.bytes, privacy: .public) bytes")
    guard case .arrived(let roots) = await FileReceiving.receive(offer, on: stream, into: arrival.store),
      let first = roots.first
    else {
      Log.files.notice("A transfer ended before it arrived")
      return
    }
    // Out of the session's folder before anything is handed over: an app that takes a drop holds only its path.
    let items = landing.folder.keep(roots.map { arrival.folder.appending(path: $0) })
    let (outcome, name) = await place(items, first, spot: spot, point: point, landing, posting, gate)
    Log.files.notice("A transfer arrived: \(String(describing: outcome), privacy: .public)")
    try? await stream.send(.landed(FileLanding(outcome: outcome, name: name)))
    await arrived(name, roots.count)
  }

  // Pasted: files received into a folder of Echo's own and kept as a drop's are, a picture into memory; then put on
  // the clipboard, for the ⌘V the viewer sends once it hears so. Only a paste of files shows on the banner: a picture
  // only changes the clipboard, as pasted text does.
  private static func paste(
    _ offer: FileOffer,
    on stream: SideStream<FileMessage>,
    landing: Landing,
    posting: Posting,
    gate: InputGate,
    arrived: @Sendable (String, Int) async -> Void
  ) async {
    guard let (store, pasted) = into(offer, landing) else {
      try? await stream.send(.refuse(.cantUseFolder))
      return
    }
    do {
      try await stream.send(.accept)
    } catch {
      store.discard()
      return
    }
    Log.files.notice("A paste began: \(offer.items, privacy: .public) items, \(offer.bytes, privacy: .public) bytes")
    guard case .arrived(let roots) = await FileReceiving.receive(offer, on: stream, into: store),
      let first = roots.first
    else {
      Log.files.notice("A paste ended before it arrived")
      return
    }
    // As at the offer: a viewer that may no longer control this Mac, or a screen locked since, takes nothing here.
    guard gate.isAllowed, !gate.isLocked else {
      store.discard()
      try? await stream.send(.failed(.cancelled))
      return
    }
    // A picture that isn't the PNG it goes on the clipboard as is never put there.
    guard let pasted = pasted(roots) else {
      try? await stream.send(.failed(.badEntry))
      return
    }
    guard await posting.copy(pasted) else {
      Log.files.error("A paste couldn't go on the clipboard")
      try? await stream.send(.failed(.couldntWrite))
      return
    }
    Log.files.notice("A paste is on the clipboard")
    try? await stream.send(.landed(FileLanding(outcome: .onClipboard, name: first)))
    if offer.purpose == .pastedFiles {
      await arrived(first, roots.count)
    }
  }

  // Where a paste is written, and what it is once whole: a picture in memory, nil unless a PNG, or files in a folder
  // of their own, kept out of the session's folder before they go on the clipboard. Nil when no folder could be made.
  private static func into(
    _ offer: FileOffer,
    _ landing: Landing
  ) -> (store: FileStore, pasted: @Sendable ([String]) -> ClipboardFiles?)? {
    guard offer.purpose == .pastedFiles else {
      let picture = HeldPicture(expecting: offer.bytes)
      return (picture.store, { _ in HeldPicture.isPNG(picture.bytes) ? .picture(picture.bytes) : nil })
    }
    guard let arrival = landing.folder.arrival() else {
      return nil
    }
    return (arrival.store, { roots in .files(landing.folder.keep(roots.map { arrival.folder.appending(path: $0) })) })
  }

  // Dropped where the viewer let go, else saved into the folder there, else shown where it arrived.
  private static func place(
    _ items: [URL],
    _ first: String,
    spot: DropSpot?,
    point: CGPoint?,
    _ landing: Landing,
    _ posting: Posting,
    _ gate: InputGate
  ) async -> (FileOutcome, String) {
    let controlling = gate.isAllowed && !gate.isLocked
    let now = point.map(landing.spot)
    var placement = Placement.first(at: spot, now: now, controlling: controlling)
    let still = now == spot
    Log.files.notice(
      """
      Let go on \(spot?.kind ?? "no screen", privacy: .public), still there \(still, privacy: .public), \
      controlling \(controlling, privacy: .public): \(String(describing: placement), privacy: .public)
      """
    )
    if placement == .post, let point {
      if await posting.drop(items, point) {
        return (.dropped, first)
      }
      placement = Placement.instead(of: spot)
    }
    if case .save(let folder) = placement, let saved = landing.save(items, folder) {
      return (.saved, saved)
    }
    await landing.folder.reveal(items)
    return (.shown, first)
  }
}
