/// How a sharing Mac shows itself on the local network: Echo's Bonjour service, under the Mac's name, with the
/// host name to dial in its TXT record.
public struct Advert: Equatable, Sendable {
  /// Echo's Bonjour service type.
  public static let type = "_echo-mac._udp"
  static let hostKey = "host"

  /// The Mac's name, as people call it.
  public var name: String
  /// Its local host name, such as "issbook.local".
  public var host: String

  /// Creates the advert.
  ///
  /// - Parameters:
  ///   - name: The Mac's name.
  ///   - host: Its local host name.
  public init(name: String, host: String) {
    self.name = name
    self.host = host
  }
}
