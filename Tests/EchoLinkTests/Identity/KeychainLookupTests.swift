import Security
import Testing

@testable import EchoLink

struct KeychainLookupTests {
  @Test("only nothing there means none: a locked keychain or any other failure is unknown, so no new key replaces one")
  func meanings() {
    #expect(KeychainLookup(errSecSuccess) == .found)
    #expect(KeychainLookup(errSecItemNotFound) == .absent)
    for status in [errSecInteractionNotAllowed, errSecAuthFailed, errSecMissingEntitlement, errSecNotAvailable] {
      #expect(KeychainLookup(status) == .unreadable)
    }
  }
}
