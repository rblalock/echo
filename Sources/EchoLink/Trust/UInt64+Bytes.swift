import Foundation

extension UInt64 {
  /// Its eight bytes, most significant first.
  var bigEndianBytes: Data {
    let shifts = stride(from: UInt64.bitWidth - UInt8.bitWidth, through: 0, by: -UInt8.bitWidth)
    return Data(shifts.map { UInt8(truncatingIfNeeded: self >> $0) })
  }
}
