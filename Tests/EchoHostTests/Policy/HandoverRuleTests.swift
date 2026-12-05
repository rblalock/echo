import CryptoKit
import EchoLink
import Foundation
import Testing

@testable import EchoHost

struct HandoverRuleTests {
  private let viewer = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let other = KeyHash(bytes: Data(SHA256.hash(data: Data("other".utf8))))

  @Test("the same viewer back with the pointer as it was keeps the picture; anyone else stops it")
  func closing() {
    #expect(HandoverRule.closing((viewer, false), for: viewer, showingPointer: false) == .handOver)
    #expect(HandoverRule.closing((viewer, false), for: viewer, showingPointer: true) == .goodbye)
    #expect(HandoverRule.closing((viewer, false), for: other, showingPointer: false) == .goodbye)
  }
}
