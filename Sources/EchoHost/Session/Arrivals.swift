import EchoLink
import EchoWire
import Foundation

/// Files the viewer drops on this Mac, or pastes, one transfer at a time, a later one waiting its turn: each offer
/// checked by ``DropGate``, the files received into a folder of Echo's own and kept once whole, a pasted picture into
/// memory; then dropped files put where the viewer let them go, as ``Placement`` says, and pasted ones on the
/// clipboard, and the viewer told what became of them. A drop whose stream ends before its last word is held, as
/// ``HeldTransfers`` keeps it, for the viewer to take up on a later stream, and so is the last word of one that
/// ended; a paste never is, as one landing late could overwrite a newer copy here.
struct Arrivals {
  /// How a stream of files arriving begins: with an offer, or resuming a drop.
  enum Opening: Sendable {
    /// Files offered, from their start.
    case offer(FileOffer)
    /// A drop the link cut, taken up.
    case resume(FileResume)
  }

  /// The viewer's key, which what is held goes by.
  let viewer: KeyHash
  /// What this Mac keeps of drops whose link was cut, across sessions.
  let keeper: HeldTransfers<HeldDrop>
  /// Where files arrive and go.
  let landing: Landing
  /// This Mac's input, which posts the drop in turn with the viewer's.
  let posting: Posting
  /// Whether the viewer may control this Mac now, and whether it is locked.
  let gate: InputGate
  /// Told the first item's name as it landed, and how many items were at the top, for the banner.
  let arrived: @Sendable (String, Int) async -> Void

  /// Takes each transfer the viewer offers or resumes until the session stops taking them.
  ///
  /// - Parameter openings: Each transfer's first message, on its stream.
  func take(_ openings: AsyncStream<(SideStream<FileMessage>, Opening)>) async {
    for await (stream, opening) in openings {
      switch opening {
      case .offer(let offer):
        // A new transfer from the viewer drops what it left, before the room is judged.
        let ticket = await keeper.begin(viewer)
        let kept = await take(offer, on: stream)
        await keeper.end(ticket, keeping: kept.map { ($0, offer) })
      case .resume(let resume):
        await self.resume(resume, on: stream)
      }
      await stream.end()
    }
  }

  private func take(_ offer: FileOffer, on stream: SideStream<FileMessage>) async -> HeldDrop? {
    // A picture is held in memory: no folder is made for it, and the disk's room isn't its limit.
    let room = offer.purpose == .pastedPicture ? nil : landing.folder.room()
    if let refusal = DropGate.refusal(for: offer, mayDrop: gate.isAllowed, locked: gate.isLocked, room: room) {
      Log.files.notice("A transfer was refused: \(String(describing: refusal), privacy: .public)")
      try? await stream.send(.refuse(refusal))
      return nil
    }
    switch offer.purpose {
    case .dropped:
      return await drop(offer, on: stream)
    case .pastedFiles, .pastedPicture:
      await paste(offer, on: stream)
      return nil
    // Turned away at the door: what is dragged out of the picture goes only from this Mac.
    case .dragged:
      return nil
    }
  }

  private func drop(_ offer: FileOffer, on stream: SideStream<FileMessage>) async -> HeldDrop? {
    // What is under the point now, as the person let go there, before the bytes take their time.
    let point = await posting.point(offer.x, offer.y)
    let spot = point.map(landing.spot)
    guard let arrival = landing.folder.arrival() else {
      try? await stream.send(.refuse(.cantUseFolder))
      return nil
    }
    do {
      try await stream.send(.accept)
    } catch {
      arrival.store.discard()
      return nil
    }
    Log.files.notice("A transfer began: \(offer.items, privacy: .public) items, \(offer.bytes, privacy: .public) bytes")
    let received = await FileReceiving.receive(offer, on: stream, into: arrival.store)
    return await land(received, in: arrival.folder, point: point, spot: spot, on: stream)
  }

  // Takes up the drop held for this viewer that began with the resume's offer.
  private func resume(_ resume: FileResume, on stream: SideStream<FileMessage>) async {
    guard let (held, ticket) = await keeper.take(viewer, offer: resume.offer) else {
      Log.files.notice("A resume was refused: nothing is held")
      try? await stream.send(.refuse(.gone))
      return
    }
    let kept = await goOn(with: held, resume, on: stream)
    await keeper.end(ticket, keeping: kept.map { ($0, resume.offer) })
  }

  // A held drop: its last word said again, or what arrived of it gone on with, judged again as an offer is, with only
  // what is still to come needing room. A refusal a resume can't carry, as for a folder that can't be used, says gone,
  // which is then true. A cancel told this way still reads back what arrived before it reads the cancel.
  private func goOn(
    with held: HeldDrop,
    _ resume: FileResume,
    on stream: SideStream<FileMessage>
  ) async -> HeldDrop? {
    let offer = resume.offer
    switch held {
    case .landed(let landing):
      try? await stream.send(.landed(landing))
      return held
    case .failed(let failure):
      try? await stream.send(.failed(failure))
      return held
    case .partial(let partial, let folder, let point, let spot):
      let refusal = DropGate.refusal(
        for: offer,
        mayDrop: gate.isAllowed,
        locked: gate.isLocked,
        room: landing.folder.room(),
        written: partial.written
      )
      guard refusal == nil, let adopted = landing.adopt(folder) else {
        let refused = refusal.flatMap { resume.allows($0) ? $0 : nil } ?? .gone
        Log.files.notice("A resume was refused: \(String(describing: refused), privacy: .public)")
        try? await stream.send(.refuse(refused))
        held.discard()
        return nil
      }
      let (item, offset) = partial.held
      Log.files.notice("A transfer resumed at item \(item, privacy: .public), \(offset, privacy: .public) bytes in")
      let received = await FileReceiving.resume(partial.moved(to: adopted.store), on: stream)
      return await land(received, in: adopted.folder, point: point, spot: spot, on: stream)
    }
  }

  // What became of a drop's receive: whole, it is put where the viewer let it go and remembered by its landing; cut,
  // its folder moves out of the session's to be held; failed, it is remembered so.
  private func land(
    _ received: FileArrival,
    in folder: URL,
    point: CGPoint?,
    spot: DropSpot?,
    on stream: SideStream<FileMessage>
  ) async -> HeldDrop? {
    switch received {
    case .arrived(let roots):
      guard let first = roots.first else {
        return nil
      }
      // Out of the session's folder before anything is handed over: an app that takes a drop holds only its path.
      let items = landing.folder.keep(roots.map { folder.appending(path: $0) })
      let (outcome, name) = await place(items, first, spot: spot, point: point)
      Log.files.notice("A transfer arrived: \(String(describing: outcome), privacy: .public)")
      let landed = FileLanding(outcome: outcome, name: name)
      try? await stream.send(.landed(landed))
      await arrived(name, roots.count)
      return .landed(landed)
    case .cut(let partial):
      Log.files.notice("A transfer was cut short")
      guard let moved = landing.hold(folder) else {
        partial.store.discard()
        return nil
      }
      return .partial(partial.moved(to: moved.store), folder: moved.folder, point: point, spot: spot)
    case .failed(let failure):
      Log.files.notice("A transfer ended before it arrived")
      return .failed(failure)
    case .refused:
      return nil
    }
  }

  // Pasted: files received into a folder of Echo's own and kept as a drop's are, a picture into memory; then put on
  // the clipboard, for the ⌘V the viewer sends once it hears so. Only a paste of files shows on the banner: a picture
  // only changes the clipboard, as pasted text does.
  private func paste(_ offer: FileOffer, on stream: SideStream<FileMessage>) async {
    guard let (store, pasted) = into(offer) else {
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
    let received = await FileReceiving.receive(offer, on: stream, into: store)
    guard case .arrived(let roots) = received, let first = roots.first else {
      if case .cut = received {
        store.discard()
      }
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
  private func into(_ offer: FileOffer) -> (store: FileStore, pasted: @Sendable ([String]) -> ClipboardFiles?)? {
    guard offer.purpose == .pastedFiles else {
      let picture = HeldPicture(expecting: offer.bytes)
      return (picture.store, { _ in HeldPicture.isPNG(picture.bytes) ? .picture(picture.bytes) : nil })
    }
    guard let arrival = landing.folder.arrival() else {
      return nil
    }
    let folder = landing.folder
    return (arrival.store, { roots in .files(folder.keep(roots.map { arrival.folder.appending(path: $0) })) })
  }

  // Dropped where the viewer let go, else saved into the folder there, else shown where it arrived.
  private func place(_ items: [URL], _ first: String, spot: DropSpot?, point: CGPoint?) async -> (FileOutcome, String) {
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
