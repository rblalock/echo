import EchoLink

extension PairedMac {
  /// How Settings' list tells this Mac apart.
  var rowID: String {
    key.bytes.base64EncodedString()
  }
}
