/// What Settings draws: every pane's rows, in the app's words.
public struct SettingsState: Equatable, Sendable {
  /// The panes' names.
  public var paneTitles: [SettingsPane: String]
  /// The switch that shares this Mac.
  public var share: SwitchRowState
  /// Why sharing couldn't start, under its switch; nil while nothing is wrong.
  public var shareProblem: WarningRowState?
  /// "Shown to your other Macs as".
  public var nameTitle: String
  /// Its name.
  public var name: String
  /// "New Macs".
  public var newMacsTitle: String
  /// That each new Mac still asks.
  public var newMacsDetail: String
  /// What a new Mac may do, as the prompt first offers it: "Watch and control".
  public var watchAndControl: String
  /// "Only watch".
  public var onlyWatch: String
  /// Whether a new Mac may control, as the prompt starts.
  public var newMacsControl: Bool
  /// The permissions, with where each stands.
  public var permissions: [PermissionRowState]
  /// The switch that opens Echo at login.
  public var openAtLogin: SwitchRowState
  /// Why Open at login didn't change, under its switch; nil while nothing is wrong.
  public var openAtLoginProblem: WarningRowState?
  /// "Allowed to open this Mac".
  public var rememberedTitle: String
  /// The Macs allowed to open this one without asking.
  public var remembered: [RememberedMac]
  /// What the list says when no Mac is remembered.
  public var rememberedEmpty: String
  /// What remembering means.
  public var rememberedFootnote: String
  /// "Forget".
  public var forget: String
  /// The Macs this one opens as paired.
  public var opened: [RememberedMac]
  /// "Opened from this Mac".
  public var openedTitle: String
  /// What the list says when this Mac opens none.
  public var openedEmpty: String
  /// What forgetting one of them means.
  public var openedFootnote: String
  /// The Macs found that may not open this one: the panel's list, so Settings shows every Mac the panel does.
  public var others: [RememberedMac]
  /// "Other Macs".
  public var othersTitle: String
  /// What the list says when no other Mac is found.
  public var othersEmpty: String
  /// The switch that shows the stats over the picture.
  public var showStats: SwitchRowState
  /// The switch that sends system shortcuts to the other Mac.
  public var systemShortcuts: SwitchRowState
  /// "Take or give back control".
  public var takeControlTitle: String
  /// The shortcut that takes or gives back control.
  public var takeControlKeys: String
  /// Whether system shortcuts can go, as Accessibility here allows.
  public var keyboardFootnote: String
  /// The app's name, at the top of About.
  public var appName: String
  /// The app's version.
  public var version: String
  /// About's closing note.
  public var aboutNote: String

  /// Creates the state.
  public init(
    paneTitles: [SettingsPane: String],
    share: SwitchRowState,
    shareProblem: WarningRowState?,
    nameTitle: String,
    name: String,
    newMacsTitle: String,
    newMacsDetail: String,
    watchAndControl: String,
    onlyWatch: String,
    newMacsControl: Bool,
    permissions: [PermissionRowState],
    openAtLogin: SwitchRowState,
    openAtLoginProblem: WarningRowState?,
    remembered: [RememberedMac],
    rememberedEmpty: String,
    rememberedFootnote: String,
    forget: String,
    opened: [RememberedMac],
    openedTitle: String,
    openedEmpty: String,
    openedFootnote: String,
    others: [RememberedMac],
    othersTitle: String,
    rememberedTitle: String,
    othersEmpty: String,
    showStats: SwitchRowState,
    systemShortcuts: SwitchRowState,
    takeControlTitle: String,
    takeControlKeys: String,
    keyboardFootnote: String,
    appName: String,
    version: String,
    aboutNote: String
  ) {
    self.paneTitles = paneTitles
    self.share = share
    self.shareProblem = shareProblem
    self.nameTitle = nameTitle
    self.name = name
    self.newMacsTitle = newMacsTitle
    self.newMacsDetail = newMacsDetail
    self.watchAndControl = watchAndControl
    self.onlyWatch = onlyWatch
    self.newMacsControl = newMacsControl
    self.permissions = permissions
    self.openAtLogin = openAtLogin
    self.openAtLoginProblem = openAtLoginProblem
    self.remembered = remembered
    self.rememberedEmpty = rememberedEmpty
    self.rememberedFootnote = rememberedFootnote
    self.forget = forget
    self.opened = opened
    self.openedTitle = openedTitle
    self.openedEmpty = openedEmpty
    self.openedFootnote = openedFootnote
    self.others = others
    self.othersTitle = othersTitle
    self.rememberedTitle = rememberedTitle
    self.othersEmpty = othersEmpty
    self.showStats = showStats
    self.systemShortcuts = systemShortcuts
    self.takeControlTitle = takeControlTitle
    self.takeControlKeys = takeControlKeys
    self.keyboardFootnote = keyboardFootnote
    self.appName = appName
    self.version = version
    self.aboutNote = aboutNote
  }
}
