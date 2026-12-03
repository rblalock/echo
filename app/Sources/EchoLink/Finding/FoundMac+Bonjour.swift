import EchoWire

extension FoundMac {
  private static let hostCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789.-")
  private static let longestHost = 253

  /// A Mac from a Bonjour advert, or nil when the advert's host isn't a host name: its name is cleaned as any name
  /// shown before the Mac is trusted.
  ///
  /// - Parameters:
  ///   - name: The service's name.
  ///   - host: The host name in its TXT record.
  init?(advertised name: String, host: String) {
    let lowered = host.lowercased()
    guard !lowered.isEmpty, lowered.count <= Self.longestHost, lowered.allSatisfy(Self.hostCharacters.contains) else {
      return nil
    }
    let shown = WireText.fitted(name)
    self.init(name: shown.isEmpty ? lowered : shown, address: lowered, online: true)
  }
}
