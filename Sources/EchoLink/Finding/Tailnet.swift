/// The Macs on the person's tailnet. A seam: the live one asks Tailscale once, tests give a list.
public struct Tailnet: Sendable {
  /// The Macs, online first.
  public var macs: @Sendable () async -> [FoundMac]

  /// Creates a tailnet from how to list its Macs.
  ///
  /// - Parameter macs: Lists the Macs.
  public init(macs: @escaping @Sendable () async -> [FoundMac]) {
    self.macs = macs
  }
}
