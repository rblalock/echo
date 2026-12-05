import Foundation
import Network
import Security

/// How both Macs set up QUIC: one port, Echo's ALPN, this Mac's certificate, and a check of the other's key.
///
/// The `sec_*_copy_ref` calls hand back a retained reference, which `takeRetainedValue` balances.
enum LinkParameters {
  static let port: UInt16 = 7678
  // Never versioned: a Mac of another version must still connect, so the hello can say it runs another version.
  static let alpn = "echo"
  // How long a connection has to open its three lanes: a working Mac does it in one round trip, so this only bounds
  // one that connected and then said nothing.
  static let laneLimit = Duration.seconds(5)
  // Two-way streams the other Mac may have open at once: the three lanes and a transfer each way, with room to spare.
  // Network's default is 8; after those, it grants a new stream only as an earlier one is let go, one at a time, and
  // a larger allowance buys no more at once (macOS 26.2 and 27, loopback and Wi-Fi). The accepting side keeps every
  // stream, as `SideHold` says, and raises the allowance by one itself as each side stream's transfer ends: 200
  // streams opened one after another in 71 ms with every one kept (loopback, macOS 27), where keeping without raising
  // stopped at the 8th.
  static let streams = 16
  // How long opening a side stream may take before its transfer fails and the session goes on: a round trip's grant
  // on the worst Wi-Fi measured (p95 150 ms, a few hundred in its bad moments), well past. On one such link the grant
  // stopped coming for good after some thousands of streams, which only this bounds.
  static let sideLimit = Duration.seconds(2)

  /// The parameters both sides use: QUIC with this Mac's certificate and a check of the other's key, marked as
  /// interactive video so the network schedules it ahead of bulk traffic.
  ///
  /// - Parameters:
  ///   - identity: This Mac's certificate.
  ///   - accepts: Whether the other Mac's key may connect, asked during the handshake.
  /// - Returns: The parameters.
  static func parameters(
    _ identity: Identity,
    accepts: @escaping @Sendable (KeyHash) async -> Bool
  ) -> NWParametersBuilder<QUIC> {
    NWParametersBuilder<QUIC>.parameters {
      QUIC(alpn: [alpn])
        .initialMaxBidirectionalStreams(streams)
        .tls.localIdentity(identity.tls)
        .tls.peerAuthentication(.required)
        .tls.certificateValidator { _, trust in
          guard let key = peer(in: trust) else {
            return false
          }
          return await accepts(key)
        }
    }
    .serviceClass(.interactiveVideo)
  }

  /// Fires `ending` once a connection's state says it is over.
  ///
  /// - Parameters:
  ///   - state: The connection's new state.
  ///   - ending: Its ending.
  static func report(_ state: NetworkChannel<QUIC>.State, to ending: Ending) {
    switch state {
    case .failed, .cancelled:
      ending.finish()
    default:
      break
    }
  }

  /// The other Mac's key, once the handshake is done.
  ///
  /// Read it only after a stream has opened: before that, Network stops the process.
  static func peer(of connection: NetworkConnection<QUIC>) -> KeyHash? {
    var key: KeyHash?
    sec_protocol_metadata_access_peer_certificate_chain(connection.securityProtocolMetadata) { certificate in
      if key == nil {
        let reference = unsafe sec_certificate_copy_ref(certificate)
        key = KeyHash(of: unsafe reference.takeRetainedValue())
      }
    }
    return key
  }

  private static func peer(in trust: sec_trust_t) -> KeyHash? {
    let reference = unsafe sec_trust_copy_ref(trust)
    let chain = SecTrustCopyCertificateChain(unsafe reference.takeRetainedValue()) as? [SecCertificate]
    return chain?.first.flatMap(KeyHash.init(of:))
  }
}
