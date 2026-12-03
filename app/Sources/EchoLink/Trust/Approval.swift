/// What the shared Mac's person and memory decide while a new Mac pairs, as
/// ``Admission/admit(_:as:paired:approval:pause:)`` asks it.
public struct Approval: Sendable {
  /// Whether a new exchange may start: one at a time, and only a few while pairing is on, so the code can't be
  /// tried again and again until it matches another Mac's.
  public var begin: @Sendable () async -> Bool
  /// Asks the person to compare the code and allow pairing; cancelled if the viewer leaves first.
  public var ask: @Sendable (PairingRequest) async -> Bool
  /// Saves the viewer once allowed, before it is told so.
  public var remember: @Sendable (_ name: String) async throws(LinkError) -> Void

  /// Creates the approval.
  ///
  /// - Parameters:
  ///   - begin: Whether a new exchange may start.
  ///   - ask: Asks the person.
  ///   - remember: Saves the allowed viewer.
  public init(
    begin: @escaping @Sendable () async -> Bool,
    ask: @escaping @Sendable (PairingRequest) async -> Bool,
    remember: @escaping @Sendable (_ name: String) async throws(LinkError) -> Void
  ) {
    self.begin = begin
    self.ask = ask
    self.remember = remember
  }
}
