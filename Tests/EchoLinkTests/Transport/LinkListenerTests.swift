#if DEBUG
  import EchoTestSupport
  import EchoWire
  import Foundation
  import Network
  import Security
  import Testing

  @testable import EchoLink

  struct LinkListenerTests {
    @Test(
      "a stream that ends before its lane byte, as a probe that hangs up at once leaves, can't stop its Mac's lanes",
      .timeLimit(.minutes(1))
    )
    func emptyStream() async throws {
      let host = try Self.identity("host")
      let viewer = try Self.identity("viewer")
      let port = UInt16.random(in: 40_000...60_000)
      let (peers, arrived) = AsyncStream.makeStream(of: KeyHash.self)
      // The sessions end with the listener, so one that can't listen fails the test rather than leaving it waiting.
      let listening = Task {
        defer { arrived.finish() }
        try await LinkListener(identity: host, advert: nil, port: port)
          .run { link in arrived.yield(link.peer) }
      }
      defer { listening.cancel() }
      var sessions = peers.makeAsyncIterator()
      // Dialled first, so the listener is known to be up before the probe connects.
      let first = try await Self.dial(port, as: viewer)
      #expect(await sessions.next() == viewer.keyHash)
      let probe = NetworkConnection<QUIC>(
        to: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(integerLiteral: port)),
        using: LinkParameters.parameters(viewer) { _ in true }
      )
      let empty = try await probe.openStream()
      try await empty.send(Data(), endOfStream: true)
      // The probe's own lanes come after its empty stream, so its session shows the empty one was read first.
      var lanes = [empty]
      for lane in [Lane.control, .input, .video] {
        let stream = try await probe.openStream()
        try await stream.send(Data([lane.rawValue]))
        lanes.append(stream)
      }
      #expect(await sessions.next() == viewer.keyHash)
      withExtendedLifetime((first, probe, lanes)) {}
    }

    private static func dial(_ port: UInt16, as viewer: Identity) async throws -> Link {
      try await LinkDialer.dial(
        "127.0.0.1",
        port: port,
        name: "host",
        identity: viewer,
        expecting: nil,
        within: .seconds(10)
      )
    }

    private static func identity(_ name: String) throws -> Identity {
      let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
      let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
      return try #require(Identity(privateKey: key, name: name, counter: .unsaved()))
    }
  }
#endif
