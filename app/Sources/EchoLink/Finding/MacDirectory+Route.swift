extension MacDirectory {
  /// Where the Mac at `address` was found in the last look: on the tailnet before the local network, as a Mac on both
  /// is reached over the tailnet.
  ///
  /// - Parameter address: The Mac's address.
  /// - Returns: The route, or nil for a Mac not found now, such as a paired Mac away.
  public func route(to address: String) -> MacRoute? {
    if onTailnet.contains(where: { $0.address == address }) {
      return .tailnet
    }
    if onNetwork.contains(where: { $0.address == address }) {
      return .network
    }
    return nil
  }
}
