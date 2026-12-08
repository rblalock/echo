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
    store = PairedMacsStore(
      keeping: .keychain(),
      seal: identity.seal,
      file: configuration.pairedMacsFile,
      lock: ListLock(configuration.pairedMacsLock)
    )
    localHost = configuration.localHost
  }

  /// This Mac with a certificate and paired Macs already made, as a test makes them, and no local host name.
  ///
  /// - Parameters:
  ///   - name: Its name.
  ///   - identity: Its certificate.
  ///   - store: Its paired Macs.
  ///   - keyMoved: Whether its key was made anew.
  init(name: String, identity: Identity, store: PairedMacsStore, keyMoved: Bool = false) {
    self.name = name
    self.identity = identity
    self.store = store
    self.keyMoved = keyMoved
    localHost = nil
  }

  /// How this Mac shows itself on the local network while shared.
  ///
  /// - Parameter name: The name it is shown by.
  /// - Returns: The advert, or nil without a local host name.
  func advert(as name: String) -> Advert? {
    localHost.map { Advert(name: name, host: $0) }
  }
}
