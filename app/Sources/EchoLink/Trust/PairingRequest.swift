/// A Mac asking to pair, as the person at the shared Mac sees it.
public struct PairingRequest: Equatable, Sendable {
  /// The asking Mac's name.
  public let name: String
  /// The code both Macs show.
  public let code: PairingCode

  /// Creates a request.
  ///
  /// - Parameters:
  ///   - name: The asking Mac's name.
  ///   - code: The code both Macs show.
  public init(name: String, code: PairingCode) {
    self.name = name
    self.code = code
  }
}
