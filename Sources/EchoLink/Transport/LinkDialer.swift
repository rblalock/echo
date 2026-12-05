import EchoWire
import Foundation
import Network

/// The viewer's side: reaches a Mac, proves who both are, and opens the three lanes.
public enum LinkDialer {
  /// Connects to the Mac at `address`.
  ///
  /// QUIC finishes this side of the handshake first, so the other Mac may still refuse this one after the link
  /// returns: only its welcome proves it let this Mac in.
  ///
  /// - Parameters:
  ///   - address: A host name or address.
  ///   - name: The Mac's name, for the sentence when it can't be reached.
  ///   - identity: This Mac's certificate.
  ///   - expecting: The key it was paired with, or nil to accept any key while pairing.
  ///   - limit: How long to try, ``limit`` unless said. From four seconds, a connection that hasn't opened by half of
  ///     it is tried once more, afresh.
  /// - Returns: The link.
  /// - Throws: ``LinkError/otherKey(_:)`` when it answers with another key than `expecting`;
  ///   ``LinkError/unreachable(_:)`` when it doesn't answer in time; ``LinkError/closed`` when the connection ends
  ///   before its lanes are open.
  public static func dial(
    _ address: String,
    name: String,
    identity: Identity,
    expecting: KeyHash?,
    within limit: Duration = LinkDialer.limit
  ) async throws(LinkError) -> Link {
    try await dial(
      .hostPort(host: NWEndpoint.Host(address), port: NWEndpoint.Port(integerLiteral: LinkParameters.port)),
      name: name,
      identity: identity,
      expecting: expecting,
      within: limit
    )
  }

  #if DEBUG
    /// Connects through a relay on this Mac at `address` and `port`, as ``dial(_:name:identity:expecting:within:)``
    /// connects to a Mac, the key still proven by the Mac's own handshake: a debug build's way to make a real stall.
    public static func dial(
      _ address: String,
      port: UInt16,
      name: String,
      identity: Identity,
      expecting: KeyHash?,
      within limit: Duration
    ) async throws(LinkError) -> Link {
      try await dial(
        .hostPort(host: NWEndpoint.Host(address), port: NWEndpoint.Port(integerLiteral: port)),
        name: name,
        identity: identity,
        expecting: expecting,
        within: limit
      )
    }
  #endif

  private static func dial(
    _ endpoint: NWEndpoint,
    name: String,
    identity: Identity,
    expecting: KeyHash?,
    within limit: Duration
  ) async throws(LinkError) -> Link {
    guard limit >= retriedFrom else {
      return try await attempt(endpoint, name: name, identity: identity, expecting: expecting, within: limit)
    }
    let first = limit / 2
    do {
      return try await attempt(endpoint, name: name, identity: identity, expecting: expecting, within: first)
    } catch .unreachable {
      return try await attempt(endpoint, name: name, identity: identity, expecting: expecting, within: limit - first)
    }
  }

  /// How long a dial tries unless told: enough for a handshake across the world and back on a slow link, short enough
  /// that a Mac that isn't there is reported while the person still waits.
  public static let limit = Duration.seconds(5)

  // A dial this long tries twice, the second time on a fresh connection from a new port. Seen on macOS 26.2 over
  // Tailscale: a handshake whose first packets came 600 ms late, as the shared Mac's Wi-Fi woke, was split by the
  // shared Mac across seven half-open connections from the one port, so none finished and the dial ran out at 5 s; a
  // new dial a few seconds later finished in 50 ms. A working handshake takes a round trip or two, well within half.
  private static let retriedFrom = Duration.seconds(4)

  private static func attempt(
    _ endpoint: NWEndpoint,
    name: String,
    identity: Identity,
    expecting: KeyHash?,
    within limit: Duration
  ) async throws(LinkError) -> Link {
    let ending = Ending()
    // Told when the Mac presents a key other than the pinned one, so the dial ends at once and the person is told
    // that, not that it is away.
    let (refusals, refuse) = AsyncStream<LinkError>.makeStream()
    let connection = NetworkConnection<QUIC>(
      to: endpoint,
      using: LinkParameters.parameters(identity) { key in
        let accepted = accepts(key, expecting: expecting)
        if !accepted {
          refuse.yield(.otherKey(name))
        }
        return accepted
      }
    )
    .onStateUpdate { _, state in
      LinkParameters.report(state, to: ending)
    }
    // A real dial waits on the real clock: it is reached over the network, never in a unit test.
    let pause: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    defer { refuse.finish() }
    return try await withDeadline(limit, failure: .unreachable(name), endingOn: refusals, pause: pause) {
      () async throws(LinkError) -> Link in
      let control = LaneStream<ControlMessage>(stream: try await open(.control, on: connection))
      let input = LaneStream<InputMessage>(stream: try await open(.input, on: connection))
      let video = LaneStream<Frame>(stream: try await open(.video, on: connection))
      guard let peer = LinkParameters.peer(of: connection) else {
        throw .unreachable(name)
      }
      // QUIC drops a connection after 30 s without packets, as it is while the person decides about pairing or the
      // screen is still. Pings keep it; a Mac that is really gone still ends it after 30 s.
      connection.keepalive = .on
      return Link(
        local: identity.keyHash,
        peer: peer,
        control: control,
        input: input,
        video: video,
        ending: ending,
        opening: { () async throws(LinkError) -> SideStream<FileMessage> in
          try await withDeadline(LinkParameters.sideLimit, failure: .notOpened, pause: pause) {
            () async throws(LinkError) -> SideStream<FileMessage> in
            try await SideStream<FileMessage>.open(on: connection) { stream in
              stream.state == .ready && !ending.hasEnded && connection.state == .ready
            }
          }
        },
        quiet: { connection.keepalive = .off },
        health: { await LinkHealth.read(connection) }
      )
    }
  }

  /// Whether the Mac at `address` is sharing now, and by which key: a handshake and its lanes, then nothing, so the
  /// Mac never starts a session. Any key is taken: the probe decides nothing, and the key it brings back tells one
  /// Mac apart under two addresses, two Macs of one name, and a paired Mac whose key changed. A Mac is opened only
  /// by a dial that expects the key it was paired with.
  ///
  /// - Parameters:
  ///   - address: A host name or address.
  ///   - identity: This Mac's certificate.
  /// - Returns: Its key's hash when it answered within two seconds, or nil.
  public static func sharingKey(_ address: String, identity: Identity) async -> KeyHash? {
    (try? await dial(address, name: address, identity: identity, expecting: nil, within: .seconds(2)))?.peer
  }

  /// Whether a dial takes the key the Mac presented: only the one it was paired with, or any while pairing or probing.
  ///
  /// - Parameters:
  ///   - key: The key the Mac presented.
  ///   - expecting: The key it was paired with, or nil.
  /// - Returns: Whether the handshake goes on.
  static func accepts(_ key: KeyHash, expecting: KeyHash?) -> Bool {
    expecting.map { $0 == key } ?? true
  }

  private static func open(
    _ lane: Lane,
    on connection: NetworkConnection<QUIC>
  ) async throws(LinkError) -> QUIC.Stream<QUICStream> {
    let stream: QUIC.Stream<QUICStream>
    do {
      stream = try await connection.openStream()
    } catch {
      throw .closed
    }
    try await ShieldedSend.send(Data([lane.rawValue]), on: stream)
    return stream
  }
}
