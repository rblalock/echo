/// Sharing: This Mac's name and icon on a card of their own, the switches that share it, and its permissions.
public struct SharingPageState: Equatable, Sendable {
  /// This Mac's name, as other Macs see it.
  public var name: String
  /// The SF Symbol for its icon.
  public var symbol: String
  /// "Your other Macs see this name and icon."
  public var nameDetail: String
  /// "Edit…", which opens the editor of its name and icon.
  public var edit: String
  /// Its name and icon while they are being changed here, if they are.
  public var editor: MacEditorState?
  /// "Sharing", over the switches.
  public var sharingTitle: String
  /// The switch that shares this Mac.
  public var share: SwitchRowState
  /// Why sharing couldn't start, under its switch; nil while nothing is wrong.
  public var shareProblem: WarningRowState?
  /// What a new Mac may do.
  public var newMacs: NewMacsRowState
  /// The switch that opens Echo at login.
  public var openAtLogin: SwitchRowState
  /// Why Open at login didn't change, under its switch; nil while nothing is wrong.
  public var openAtLoginProblem: WarningRowState?
  /// "Permissions", over them.
  public var permissionsTitle: String
  /// The permissions, with where each stands.
  public var permissions: [PermissionRowState]

  /// Creates the page.
  public init(
    name: String,
    symbol: String,
    nameDetail: String,
    edit: String,
    editor: MacEditorState?,
    sharingTitle: String,
    share: SwitchRowState,
    shareProblem: WarningRowState?,
    newMacs: NewMacsRowState,
    openAtLogin: SwitchRowState,
    openAtLoginProblem: WarningRowState?,
    permissionsTitle: String,
    permissions: [PermissionRowState]
  ) {
    self.name = name
    self.symbol = symbol
    self.nameDetail = nameDetail
    self.edit = edit
    self.editor = editor
    self.sharingTitle = sharingTitle
    self.share = share
    self.shareProblem = shareProblem
    self.newMacs = newMacs
    self.openAtLogin = openAtLogin
    self.openAtLoginProblem = openAtLoginProblem
    self.permissionsTitle = permissionsTitle
    self.permissions = permissions
  }
}
