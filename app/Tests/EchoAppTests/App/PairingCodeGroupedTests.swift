import CryptoKit
import EchoLink
import EchoWire
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct PairingCodeGroupedTests {
  @Test("a code shows as two groups of three, leading zeros kept")
  func grouped() {
    // Made the real way from fixed keys and values: "007117".
    let code = PairingCode(
      host: KeyHash(bytes: Data(SHA256.hash(data: Data("host key".utf8)))),
      viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer key".utf8)))),
      hostValue: PairingBytes(InlineArray { UInt8($0) }),
      viewerValue: PairingBytes(InlineArray { UInt8(35 + $0) })
    )
    #expect(code.digits == "007117")
    #expect(code.grouped == "007 117")
  }
}
