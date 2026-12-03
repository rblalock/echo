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
