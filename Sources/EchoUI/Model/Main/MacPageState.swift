/// A Mac's page in the card: the Mac drawn large with its state on its corner, its name, how it is reached, the button
/// that opens it and a note under it.
public struct MacPageState: Equatable, Sendable {
  /// Its id, which Open sends.
  public var id: String
  /// The SF Symbol for its kind.
  public var symbol: String
  /// Its state on its corner, if any: a tick while it can be opened.
  public var badge: ViewerBadge?
  /// Its name.
  public var name: String
  /// "Reached over Tailscale", "On this network", "Offline"; nil for none.
  public var line: String?
  /// "Open Studio", "Offline", "Check…".
  public var open: String
  /// Whether Open can be pressed.
  public var canOpen: Bool
  /// Whether the page is drawn faded, as an offline Mac's is.
  public var isDimmed: Bool
  /// "Last opened today at 20:47", or what opening it does.
  public var note: String?
  /// "Edit Name and Icon…", the pencil beside its name.
  public var edit: String
  /// Its name and icon while they are being changed from its page, if they are.
  public var editor: MacEditorState?

  /// Creates the page.
  public init(
    id: String,
    symbol: String,
    badge: ViewerBadge?,
    name: String,
    line: String?,
    open: String,
    canOpen: Bool,
    isDimmed: Bool,
    note: String?,
    edit: String,
    editor: MacEditorState? = nil
  ) {
    self.id = id
    self.symbol = symbol
    self.badge = badge
    self.name = name
    self.line = line
    self.open = open
    self.canOpen = canOpen
    self.isDimmed = isDimmed
    self.note = note
    self.edit = edit
    self.editor = editor
  }
}
