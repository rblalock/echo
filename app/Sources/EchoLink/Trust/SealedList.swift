import Foundation

/// The saved file: the list's own bytes, the serial it was saved under, and this Mac's signature of both.
struct SealedList: Codable {
  // Signed first, so the signature can't be taken for one of the key's others.
  private static let label = Data("echo paired macs v1".utf8)

  let serial: UInt64
  let list: Data
  let seal: Data

  /// The bytes the signature covers.
  ///
  /// - Parameters:
  ///   - list: The list's bytes.
  ///   - serial: Its serial.
  /// - Returns: The label, the serial and the list.
  static func signed(_ list: Data, serial: UInt64) -> Data {
    label + serial.bigEndianBytes + list
  }
}
