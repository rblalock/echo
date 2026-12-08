import EchoWire
import Network

/// The shared Mac's side: listens on Echo's port and hands each connection on as a ``Link`` once its three lanes are
/// open. Any key may reach the hello; `Admission` decides who gets in.
public struct LinkListener: Sendable {
  private let identity: Identity
  private let advert: Advert?
  private let port: UInt16

  /// Creates a listener on Echo's port.
  ///
  /// - Parameters:
  ///   - identity: This Mac's certificate.
  ///   - advert: How it shows itself on the local network, if at all.
  public init(identity: Identity, advert: Advert?) {
    self.init(identity: identity, advert: advert, port: LinkParameters.port)
  }

  // The same, on another port, as a test listens beside a running Echo.
  init(identity: Identity, advert: Advert?, port: UInt16) {
    self.identity = identity
    self.advert = advert
    self.port = port
  }

  /// Listens until cancelled, running `session` for each connection; the connection ends when `session` returns.
  ///
  /// - Parameter session: The work for one connected Mac.
  /// - Throws: ``LinkError/cantListen`` when the port can't be listened on, ``LinkError/closed`` once cancelled.
  public func run(_ session: @escaping @Sendable (Link) async -> Void) async throws(LinkError) {
    do {
      let bonjour = advert.map { advert in
        BonjourListenerProvider(
          name: advert.name,
          type: Advert.type,
          txtRecord: NWTXTRecord([Advert.hostKey: advert.host])
        )
      }
      let listener = try NetworkListener<QUIC>(
        for: bonjour,
        using: LinkParameters.parameters(identity) { _ in true }
          .localPort(NWEndpoint.Port(integerLiteral: port))
      )
      let doorway = Doorway()
      try await listener.run { connection in
        await Self.serve(connection, local: identity.keyHash, doorway: doorway, session)
      }
    } catch {
      guard !Task.isCancelled else {
        throw .closed
      }
      Log.link.error("Can't listen: \(String(describing: error), privacy: .public)")
      throw .cantListen
    }
  }

  // A connection that hasn't opened all three lanes in time is dropped, so a half-open one holds nothing; one whose
  // session ended is let go as soon as Network is done with it, not when the time is up, and one turned away at the
  // door at once, for a crowd behind it. Every way out ends in an error that only means the connection is over, which
  // is the normal end of a session.
  private static func serve(
    _ connection: NetworkConnection<QUIC>,
    local: KeyHash,
    doorway: Doorway,
    _ session: @escaping @Sendable (Link) async -> Void
  ) async {
    let turnedAway = Ending()
    let ticket = doorway.enter { turnedAway.finish() }
    defer { doorway.leave(ticket) }
    let arrivals = LaneArrivals()
    let ending = Ending()
    _ = connection.onStateUpdate { _, state in
      LinkParameters.report(state, to: ending)
    }
    try? await withThrowingTaskGroup(of: Void.self) { group in
      group.addTask {
        try await Self.lanes(
          of: connection,
          local: local,
          ending: ending,
          cleared: { doorway.leave(ticket) },
          into: arrivals,
          session
        )
      }
      group.addTask {
        try await Task.sleep(for: LinkParameters.laneLimit)
        guard await arrivals.isComplete else {
          await arrivals.finish()
          throw LinkError.closed
        }
      }
      group.addTask {
        await turnedAway.wait()
        // Cancelled as the group ends for another reason: nothing to end.
        guard Task.isCancelled else {
          await arrivals.finish()
          throw LinkError.closed
        }
      }
      do {
        // The first to fail ends the rest, as the body throwing cancels them; waitForAll() would wait them out first.
        while try await group.next() != nil {}
      } catch {
        // Lanes parked waiting for the session must be let go before the group can end.
        await arrivals.finish()
        throw error
      }
    }
  }

  private static func lanes(
    of connection: NetworkConnection<QUIC>,
    local: KeyHash,
    ending: Ending,
    cleared: @escaping @Sendable () -> Void,
    into arrivals: LaneArrivals,
    _ session: @escaping @Sendable (Link) async -> Void
  ) async throws(LinkError) {
    let sides = SideArrivals()
    let grant: @Sendable () -> Void = { Self.grantStream(on: connection, unless: ending) }
    do {
      try await connection.inboundStreams { stream in
        // A stream whose lane byte never came, as a probe that hangs up at once leaves, is kept, as are those of a lane
        // this version doesn't know, which end that stream only, so a later viewer's extra lanes don't end the link.
        // Read as bytes: a stream that ends empty hands back none, which Network's typed receive traps on.
        guard let byte = try? await stream.receive(exactly: 1).content.first, let lane = try? Lane(byte: byte) else {
          EndedConnections.keep(stream)
          return
        }
        guard !lane.isSide else {
          await Self.side(stream, grant: grant, into: sides)
          return
        }
        // Every lane a viewer opens is kept, never let go, as `EndedConnections` says: on this side Network cancels the
        // handlers itself when the viewer goes, so nothing here can tell who ended a connection, and a probe from a
        // viewer's panel that hangs up at once trapped on macOS 26.2 as its streams went. With no pings from this end,
        // a connection the viewer left times out by itself.
        EndedConnections.keep(stream)
        guard let (control, input, video) = await arrivals.add(stream, as: lane) else {
          await arrivals.untilFinished()
          return
        }
        if let peer = LinkParameters.peer(of: connection) {
          await session(
            Link(
              local: local,
              peer: peer,
              control: control,
              input: input,
              video: video,
              ending: ending,
              arrivals: sides,
              cleared: cleared,
              health: { await LinkHealth.read(connection) }
            )
          )
        }
        sides.close()
        await arrivals.finish()
        throw LinkError.closed
      }
    } catch {
      throw .closed
    }
  }

  // A side stream goes to the session behind a hold that keeps it for good from the moment it arrives, as the lanes are
  // kept: on macOS 26.2 a stream let go once it is no longer connected traps, and the viewer may reset one at any
  // moment. The session ends it once its transfer is over, or it is ended at once when no session takes it; then the
  // viewer is granted one stream more. The handler waits until then, so the stream lives no shorter than it does.
  private static func side(
    _ stream: QUIC.Stream<QUICStream>,
    grant: @escaping @Sendable () -> Void,
    into sides: SideArrivals
  ) async {
    let hold = SideHold.accepted(stream, grant: grant)
    let side = SideStream<FileMessage>(holding: hold)
    if !sides.offer(side) {
      await side.end()
    }
    await hold.released.wait()
  }

  // Lets the viewer open one more stream. Network grants a new one only as an earlier one is let go, which this side
  // never does, so it raises the limit itself; with the connection ended there is nothing to grant.
  private static func grantStream(on connection: NetworkConnection<QUIC>, unless ending: Ending) {
    guard !ending.hasEnded,
      let quic = connection.metadata(definition: NWProtocolQUIC.definition) as? NWProtocolQUIC.Metadata
    else {
      return
    }
    quic.localMaxStreamsBidirectional += 1
  }
}
