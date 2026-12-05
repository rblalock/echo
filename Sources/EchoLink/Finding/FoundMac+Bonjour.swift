import EchoWire

extension FoundMac {
  /// A Mac from a Bonjour advert, or nil when the advert's host isn't a host name: its name is cleaned as any name
  /// shown before the Mac is trusted.
  ///
  /// - Parameters:
  ///   - name: The service's name.
  ///   - host: The host name in its TXT record.
  init?(advertised name: String, host: String) {
    guard let address = Self.host(host) else {
      return nil
    }
    let shown = WireText.fitted(name)
    self.init(name: shown.isEmpty ? address : shown, address: address, online: true)
  }
}
