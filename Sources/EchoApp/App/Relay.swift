#if DEBUG
  import EchoLink
  import EchoViewer

  /// Where a debug build dials every visit instead, when one is named: a relay on this Mac that forwards to the other
  /// Mac and can drop every packet for a while, so a real stall can be made on purpose. The key is still the paired
  /// Mac's, proven by its handshake, whatever address it came through.
  nonisolated struct Relay {
    /// Its host.
    let host: String
    /// Its port.
    let port: UInt16

    /// A relay named as `host:port`.
    ///
    /// - Parameter text: The name.
    init?(_ text: String) {
      guard let colon = text.lastIndex(of: ":"), colon > text.startIndex,
        let port = UInt16(text[text.index(after: colon)...]), port > 0
      else {
        return nil
      }
      host = String(text[..<colon])
      self.port = port
    }

    /// Dials every Mac through this relay.
    var dial: ViewerSession.Dial {
      { [host, port] _, name, identity, key, limit async throws(LinkError) in
        try await LinkDialer.dial(host, port: port, name: name, identity: identity, expecting: key, within: limit)
      }
    }
  }
#endif
