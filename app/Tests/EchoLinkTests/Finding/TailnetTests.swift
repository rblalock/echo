import Foundation
import LightweightCodeRequirements
import Security
import Testing

@testable import EchoLink

struct TailnetTests {
  @Test("a program Apple signed for anyone but Tailscale's team is never started in its place")
  func someoneElses() throws {
    let requirement = try OnDiskCodeRequirement(Tailnet.signedByTailscale)
    for path in ["/bin/ls", "/System/Applications/Calculator.app"] {
      var code: SecStaticCode?
      SecStaticCodeCreateWithPath(URL(filePath: path) as CFURL, [], &code)
      let result = SecStaticCodeCheckValidityWithOnDiskRequirement(
        code: try #require(code),
        flags: [],
        requirement: requirement
      )
      #expect(result.signatureIsValid)
      #expect(!result.requirementMatched)
    }
  }
}
