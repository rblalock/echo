import EchoLink

/// This Mac as both roles need it: its name, its certificate, and the Macs it is paired with.
struct ThisMac {
  let name: String
  let identity: Identity
  let store: PairedMacsStore
  /// Whether this Mac's key was made anew where only Echo can reach it, so the Macs paired before must pair again.
  let keyMoved: Bool
  /// How this Mac shows itself on the local network while shared.
  let advert: Advert?

  /// Reads this Mac's key and paired Macs, making the key the first time.
  ///
  /// - Parameter configuration: Where they live.
  /// - Throws: ``LinkError/identityUnavailable`` when the Keychain can't give or keep the key.
  init(_ configuration: Configuration) throws(LinkError) {
    name = configuration.name
    (identity, keyMoved) = try Identity.keychain(name: configuration.name)
    store = PairedMacsStore(file: configuration.pairedMacsFile, seal: identity.seal)
    advert = configuration.localHost.map { Advert(name: configuration.name, host: $0) }
  }
}
