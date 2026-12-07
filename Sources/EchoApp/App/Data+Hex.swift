import Foundation

extension Data {
  nonisolated private static let hexadecimal = 16

  /// The bytes in lowercase hexadecimal, two digits each.
  nonisolated var hex: String {
    map { byte in
      let digits = String(byte, radix: Self.hexadecimal)
      return byte < Self.hexadecimal ? "0" + digits : digits
    }
    .joined()
  }
}
