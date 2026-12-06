import EchoLink

/// What sharing this Mac looks like right now.
public struct HostState: Equatable, Sendable {
  /// A Mac asking to connect for the first time, waiting for the person to compare the code and decide.
  public var request: PairingRequest?
  /// The name of the Mac connected now.
  public var viewer: String?
  /// The key of the Mac connected now, which the names chosen for it here are kept by.
  public var viewerKey: KeyHash?
  /// Whether the Mac connected now may control this one, or only watch.
  public var viewerMayControl = false
  /// Whether Screen Recording is off for Echo here, so the Mac connected sees no picture. It holds for the session:
  /// Echo sees Screen Recording turned on only once it reopens, which ends it.
  public var pictureBlocked = false
  /// Whether the Mac connected may control this one, but Accessibility is off for Echo here, so it only watches.
  public var controlBlocked = false
  /// A problem the person should hear about, such as an allowed Mac that couldn't be saved.
  public var problem: LinkError?
  /// What last went between this Mac and the Mac connected, until the session ends.
  public var transferred: Transferred?

  /// Nothing shared yet.
  public init() {}
}
