import CryptoKit
import EchoLink
import EchoWire
import Foundation

/// A pairing code made the real way from fixed keys and values: "599397".
enum SampleCode {
  static let code = PairingCode(
    host: KeyHash(bytes: Data(SHA256.hash(data: Data("host key".utf8)))),
    viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer key".utf8)))),
    hostValue: PairingBytes(InlineArray { UInt8($0) }),
    viewerValue: PairingBytes(InlineArray { UInt8(32 + $0) })
  )
}
