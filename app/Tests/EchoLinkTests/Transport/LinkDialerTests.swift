import CryptoKit
import Foundation
import Testing

@testable import EchoLink

struct LinkDialerTests {
  private let paired = KeyHash(bytes: Data(SHA256.hash(data: Data("paired".utf8))))
  private let other = KeyHash(bytes: Data(SHA256.hash(data: Data("other".utf8))))

  @Test("a dial that expects a key takes only that key; one that expects none, a probe or a first pairing, takes any")
  func pin() {
    #expect(LinkDialer.accepts(paired, expecting: paired))
    #expect(!LinkDialer.accepts(other, expecting: paired))
    #expect(LinkDialer.accepts(other, expecting: nil))
  }
}
