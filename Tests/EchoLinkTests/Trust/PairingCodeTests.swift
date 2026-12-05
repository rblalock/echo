import CryptoKit
import EchoLink
import EchoWire
import Foundation
import Testing

struct PairingCodeTests {
  private let host = KeyHash(bytes: Data(SHA256.hash(data: Data("host key".utf8))))
  private let viewer = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer key".utf8))))
  private let hostValue = PairingBytes(InlineArray { UInt8($0) })
  private let viewerValue = PairingBytes(InlineArray { UInt8(32 + $0) })

  @Test("the code matches the one computed independently from the spec, leading zeros kept")
  func vector() {
    let code = PairingCode(host: host, viewer: viewer, hostValue: hostValue, viewerValue: viewerValue)
    #expect(code.digits == "599397")
  }

  @Test("swapping the two keys changes the code, so each Mac must use its own role")
  func roles() {
    let swapped = PairingCode(host: viewer, viewer: host, hostValue: hostValue, viewerValue: viewerValue)
    #expect(swapped.digits != "599397")
  }

  @Test("a value other than the committed one is caught")
  func reveal() {
    let commitment = PairingCode.commitment(to: viewerValue)
    #expect(PairingCode.reveals(viewerValue, commitment))
    #expect(!PairingCode.reveals(hostValue, commitment))
  }
}
