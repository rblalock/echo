/// Opening another Mac, as the menu bar follows it: only what the glyph and the Mac list need.
enum Connection: Equatable {
  /// No Mac being opened: none, or its picture shows, or the visit ended.
  case idle
  /// The Mac at `address` is being opened: until its first picture, or while reconnecting. By address, as two Macs
  /// may share a name.
  case opening(String)

  /// The address of the Mac being opened, if any.
  var opening: String? {
    guard case .opening(let address) = self else {
      return nil
    }
    return address
  }
}
