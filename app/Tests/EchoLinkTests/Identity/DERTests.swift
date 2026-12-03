import Foundation
import Testing

@testable import EchoLink

struct DERTests {
  @Test("integers with the top bit set get a leading zero, so they stay positive")
  func positiveIntegers() {
    #expect(DER.integer(Data([0x80, 0x01])) == Data([0x02, 0x03, 0x00, 0x80, 0x01]))
    #expect(DER.integer(Data([0x00, 0x00, 0x7F])) == Data([0x02, 0x01, 0x7F]))
  }

  @Test("lengths of 128 bytes and more use the long form")
  func longLength() {
    let content = Data(count: 300)
    let element = DER.element(0x04, content)
    #expect(element.prefix(4) == Data([0x04, 0x82, 0x01, 0x2C]))
  }
}
