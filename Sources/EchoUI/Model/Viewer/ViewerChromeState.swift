/// Everything a visit shows round and over the picture: in the card's header, over the picture, and in its place.
public struct ViewerChromeState: Equatable, Sendable {
  /// The other Mac's name and the state under it.
  public var name: String
  /// Where it stands.
  public var status: String
  /// The colour of the state's dot.
  public var dot: ViewerDot
  /// Whether the picture's controls show: they come back with the picture.
  public var hasPicture: Bool
  /// Watching or controlling.
  public var mode: ViewerMode
  /// Whether Control can be chosen: not while the other Mac lets this one only watch.
  public var canControl: Bool
  /// Whether control comes back by itself with the paused picture, as the person was controlling when it paused;
  /// The control shortcut then gives it back for good.
  public var controlReturns = false
  /// What the person chose, which Watch · Control shows: Control while control comes back with the paused picture,
  /// though nothing goes until it does.
  public var chosen: ViewerMode {
    controlReturns ? .controlling : mode
  }
  /// "Watch".
  public var watch: String
  /// "Control".
  public var control: String
  /// "Stats", the stats button's name.
  public var stats: String
  /// "Fit".
  public var fit: String
  /// "100%".
  public var actual: String
  /// Fit or 100%.
  public var scale: ViewerScale
  /// What VoiceOver calls Watch · Control.
  public var modeLabel: String
  /// What the pointer resting on Watch shows.
  public var watchHelp: String
  /// What the pointer resting on Control shows.
  public var controlHelp: String
  /// What VoiceOver calls Fit · 100%.
  public var scaleLabel: String
  /// The full-screen button's name: "Full Screen", or "Exit Full Screen" while in it.
  public var fullScreen: String
  /// The full-screen button's symbol: into full screen, or out of it.
  public var fullScreenSymbol: String
  /// The other Mac's displays by name, when it has more than one.
  public var displays: [String]
  /// The shown display's name, when there is a choice.
  public var shownDisplayName: String?
  /// Which of `displays` shows, by place, as two displays may share a name.
  public var shownDisplay = 0
  /// Whether the stats show.
  public var showsStats: Bool
  /// The toolbar's button: Disconnect, Cancel or Close; nil for none, as once the visit has ended and the message has
  /// its own Close.
  public var trailing: String?
  /// What fills the window when there is no picture.
  public var message: ViewerMessage?
  /// Whether the picture is drawn dimmed, as it is paused and isn't live.
  public var dimmed = false
  /// The chip over a paused picture, once it has been paused a while.
  public var reconnecting: String?
  /// The line under the chip.
  public var reconnectingDetail: String?
  /// A note at the bottom of the picture, such as why Control is greyed out.
  public var note: String?
  /// The control note, shown as control begins.
  public var controlNote: ControlNote
  /// The stats card's rows; none while the card is hidden.
  public var statsLines: [StatsLine]
  /// Files going to the other Mac, or just gone; nil for none.
  public var transfer: TransferState?
  /// Whether files dragged over the picture would go there if let go: the picture's edge lights.
  public var dropping = false
  /// Whether the note sits above the transfer chip, which takes its place at the bottom.
  public var noteRaised: Bool {
    transfer != nil
  }

  /// Creates the state.
  public init(
    name: String,
    status: String,
    dot: ViewerDot,
    hasPicture: Bool,
    mode: ViewerMode,
    canControl: Bool,
    watch: String,
    control: String,
    stats: String,
    fit: String,
    actual: String,
    scale: ViewerScale,
    modeLabel: String,
    watchHelp: String,
    controlHelp: String,
    scaleLabel: String,
    fullScreen: String,
    fullScreenSymbol: String,
    displays: [String],
    shownDisplayName: String?,
    showsStats: Bool,
    trailing: String?,
    message: ViewerMessage?,
    reconnecting: String?,
    reconnectingDetail: String?,
    note: String?,
    controlNote: ControlNote,
    statsLines: [StatsLine]
  ) {
    self.name = name
    self.status = status
    self.dot = dot
    self.hasPicture = hasPicture
    self.mode = mode
    self.canControl = canControl
    self.watch = watch
    self.control = control
    self.stats = stats
    self.fit = fit
    self.actual = actual
    self.scale = scale
    self.modeLabel = modeLabel
    self.watchHelp = watchHelp
    self.controlHelp = controlHelp
    self.scaleLabel = scaleLabel
    self.fullScreen = fullScreen
    self.fullScreenSymbol = fullScreenSymbol
    self.displays = displays
    self.shownDisplayName = shownDisplayName
    self.showsStats = showsStats
    self.trailing = trailing
    self.message = message
    self.reconnecting = reconnecting
    self.reconnectingDetail = reconnectingDetail
    self.note = note
    self.controlNote = controlNote
    self.statsLines = statsLines
  }
}
