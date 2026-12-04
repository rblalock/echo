/// What fills the window while there is no picture: the Mac, what happened and what to do, and sometimes a code, a
/// help line, a wait or the buttons that lead on.
public struct ViewerMessage: Equatable, Sendable {
  /// Whether Echo's mark swaps its parts, while connecting.
  public var isBusy: Bool
  /// The Mac drawn, as an SF Symbol of its kind; nil draws no Mac.
  public var device: String?
  /// What happened, on the Mac's corner.
  public var badge: ViewerBadge?
  /// Its title.
  public var title: String
  /// What to do.
  public var body: String
  /// What the code is, such as "This Mac shows", over it.
  public var codeLabel: String?
  /// The code to compare, while waiting for approval.
  public var code: String?
  /// The safe choice, drawn first and plain, such as Close.
  public var secondary: ViewerAction?
  /// The next step, drawn last.
  public var action: ViewerAction?
  /// The help line's lead, such as "On Studio:", when the fix is on the other Mac.
  public var help: String?
  /// The path after the help line's lead, drawn stronger.
  public var helpPath: String?
  /// The quiet line beside a spinner, drawn instead of buttons while waiting on someone.
  public var waiting: String?
  /// What Esc sends, or nil when Esc does nothing.
  public var escape: ViewerEvent?

  /// Creates the message.
  public init(
    isBusy: Bool = false,
    device: String? = nil,
    badge: ViewerBadge? = nil,
    title: String,
    body: String,
    codeLabel: String? = nil,
    code: String? = nil,
    secondary: ViewerAction? = nil,
    action: ViewerAction? = nil,
    help: String? = nil,
    helpPath: String? = nil,
    waiting: String? = nil,
    escape: ViewerEvent? = nil
  ) {
    self.isBusy = isBusy
    self.device = device
    self.badge = badge
    self.title = title
    self.body = body
    self.codeLabel = codeLabel
    self.code = code
    self.secondary = secondary
    self.action = action
    self.help = help
    self.helpPath = helpPath
    self.waiting = waiting
    self.escape = escape
  }
}
