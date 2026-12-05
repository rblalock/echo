/// The card's header: the Mac's name and where it stands, and while a visit goes on, its controls and the button that
/// leaves it.
public struct HeaderState: Equatable, Sendable {
  /// The Mac's name.
  public var name: String
  /// "Sharing", "Connecting…", "Controlling".
  public var status: String
  /// The dot before the state; nil for none.
  public var dot: ViewerDot?
  /// The picture's controls, while a picture shows: Watch · Control, Fit · 100%, the stats and full screen.
  public var controls: ViewerChromeState?
  /// "Disconnect" or "Cancel"; nil for none.
  public var leave: String?
  /// Bumped when the person clicks the picture while watching: Control bounces once.
  public var pulse: Int

  /// Creates the header.
  public init(
    name: String,
    status: String,
    dot: ViewerDot?,
    controls: ViewerChromeState?,
    leave: String?,
    pulse: Int
  ) {
    self.name = name
    self.status = status
    self.dot = dot
    self.controls = controls
    self.leave = leave
    self.pulse = pulse
  }
}
