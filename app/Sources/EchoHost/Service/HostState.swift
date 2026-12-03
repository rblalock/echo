import EchoLink

/// What sharing this Mac looks like right now.
public struct HostState: Equatable, Sendable {
  /// A Mac asking to connect for the first time, waiting for the person to compare the code and decide.
  public var request: PairingRequest?
  /// The name of the Mac connected now.
  public var viewer: String?
  /// Whether the Mac connected now may control this one, or only watch.
  public var viewerMayControl = false
  /// A problem the person should hear about, such as an allowed Mac that couldn't be saved.
  public var problem: LinkError?

  /// Nothing shared yet.
  public init() {}
}
