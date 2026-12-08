import EchoLink

/// This Mac as both roles need it: its own name, its certificate, and the Macs it is paired with.
struct ThisMac {
  /// Its name as macOS has it, which its certificate carries: a name the person chooses in Echo shows in its place,
  /// and never changes the certificate.
  let name: String
  let identity: Identity
  let store: PairedMacsStore
  /// Whether this Mac's key was made anew where only Echo can reach it, in place of one Macs were paired with, so they
  /// must pair again.
  let keyMoved: Bool
  // Its local host name, which other Macs on the network dial.
  private let localHost: String?

  /// Reads this Mac's key and paired Macs, making the key the first time.
  ///
  /// - Parameter configuration: Where they live.
  /// - Throws: ``LinkError/identityUnavailable`` when the Keychain can't give or keep the key.
  init(_ configuration: Configuration) throws(LinkError) {
    name = configuration.name
    (identity, keyMoved) = try Identity.keychain(name: configuration.name)
    store = PairedMacsStore(keeping: .keychain(), seal: identity.seal, file: configuration.pairedMacsFile)
    localHost = configuration.localHost
  }

  /// How this Mac shows itself on the local network while shared.
  ///
  /// - Parameter name: The name it is shown by.
  /// - Returns: The advert, or nil without a local host name.
  func advert(as name: String) -> Advert? {
    localHost.map { Advert(name: name, host: $0) }
  }
}
