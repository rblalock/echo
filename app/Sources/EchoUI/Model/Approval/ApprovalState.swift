/// The prompt on the shared Mac when an unknown Mac asks to use it.
public struct ApprovalState: Equatable, Sendable {
  /// "isswork wants to use this Mac".
  public var title: String
  /// Why to allow it only when expected.
  public var message: String
  /// "Check that isswork shows".
  public var codeLabel: String
  /// The code both Macs show.
  public var code: String
  /// "Let it control this Mac".
  public var control: String
  /// Whether "Let it control this Mac" is on.
  public var controls: Bool
  /// "Remember this Mac".
  public var remember: String
  /// Whether "Remember this Mac" is on.
  public var remembers: Bool
  /// "Don't Allow".
  public var deny: String
  /// "Allow".
  public var allow: String
  /// "Closes in 0:52 if you don't answer."
  public var countdown: String

  /// Creates the state.
  public init(
    title: String,
    message: String,
    codeLabel: String,
    code: String,
    control: String,
    controls: Bool,
    remember: String,
    remembers: Bool,
    deny: String,
    allow: String,
    countdown: String
  ) {
    self.title = title
    self.message = message
    self.codeLabel = codeLabel
    self.code = code
    self.control = control
    self.controls = controls
    self.remember = remember
    self.remembers = remembers
    self.deny = deny
    self.allow = allow
    self.countdown = countdown
  }
}
