import Foundation

/// Just enough of ASN.1's distinguished encoding to write one fixed kind of certificate.
enum DER {
  static func sequence(_ items: Data...) -> Data {
    element(0x30, items.reduce(Data(), +))
  }

  static func set(_ items: Data...) -> Data {
    element(0x31, items.reduce(Data(), +))
  }

  /// A context-specific constructed tag, as X.509 uses for the version and extensions.
  static func explicit(_ number: UInt8, _ content: Data) -> Data {
    element(0xA0 | number, content)
  }

  /// A positive integer from its big-endian bytes, with leading zeros dropped and one added when the top bit
  /// would read as a sign.
  static func integer(_ bytes: Data) -> Data {
    var value = Data(bytes.drop { $0 == 0 })
    if value.first.map({ $0 & 0x80 != 0 }) ?? true {
      value.insert(0, at: value.startIndex)
    }
    return element(0x02, value)
  }

  static func objectIdentifier(_ arcs: [UInt64]) -> Data {
    var content = Data([UInt8(arcs[0] * 40 + arcs[1])])
    for arc in arcs.dropFirst(2) {
      var groups = [UInt8(arc & 0x7F)]
      var rest = arc >> 7
      while rest > 0 {
        groups.insert(UInt8(rest & 0x7F) | 0x80, at: 0)
        rest >>= 7
      }
      content.append(contentsOf: groups)
    }
    return element(0x06, content)
  }

  static func utf8String(_ text: String) -> Data {
    element(0x0C, Data(text.utf8))
  }

  static func utcTime(_ text: String) -> Data {
    element(0x17, Data(text.utf8))
  }

  static func generalizedTime(_ text: String) -> Data {
    element(0x18, Data(text.utf8))
  }

  /// A bit string of whole bytes.
  static func bitString(_ bytes: Data) -> Data {
    element(0x03, Data([0]) + bytes)
  }

  static func element(_ tag: UInt8, _ content: Data) -> Data {
    Data([tag]) + length(content.count) + content
  }

  private static func length(_ count: Int) -> Data {
    guard count >= 0x80 else {
      return Data([UInt8(count)])
    }
    var bytes: [UInt8] = []
    var rest = count
    while rest > 0 {
      bytes.insert(UInt8(rest & 0xFF), at: 0)
      rest >>= 8
    }
    return Data([0x80 | UInt8(bytes.count)] + bytes)
  }
}
