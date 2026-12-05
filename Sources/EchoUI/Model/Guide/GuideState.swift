/// The permission guide: the card beside System Settings that shows how to allow Echo, step by step.
public struct GuideState: Equatable, Sendable {
  /// The status line at the card's foot.
  public enum Status: Equatable, Sendable {
    /// "Waiting for you…", while the person acts in System Settings.
    case waiting(String)
    /// "Accessibility is on." or "All set.", with a tick.
    case on(String)
    /// "Reopening…", while Echo opens again.
    case reopening(String)
  }

  /// Which permission, and where it sits among those this place needs: "1 of 2 · Accessibility".
  public var label: String
  /// What to do, such as "Drag Echo into the list"; nil when Echo must be moved first.
  public var title: String?
  /// Why the steps changed, such as an old entry left behind; nil for none.
  public var line: String?
  /// The line under the icon to drag; nil hides the icon.
  public var wellCaption: String?
  /// The checklist.
  public var steps: [GuideStep]
  /// The rarer fix, quietly under the steps; nil for none.
  public var hint: String?
  /// Where it stands.
  public var status: Status
  /// "Reopen", for when the person chose Later in macOS's sheet; nil hides it.
  public var reopen: String?
  /// "Close".
  public var close: String
  /// What to do first when Echo isn't in Applications; nil when it is.
  public var moveFirst: GuideMove?
  /// Whether the ghost may show the way into the list.
  public var showsGhost: Bool

  /// Creates the guide.
  public init(
    label: String,
    title: String?,
    line: String? = nil,
    wellCaption: String?,
    steps: [GuideStep],
    hint: String?,
    status: Status,
    reopen: String? = nil,
    close: String,
    moveFirst: GuideMove? = nil,
    showsGhost: Bool
  ) {
    self.label = label
    self.title = title
    self.line = line
    self.wellCaption = wellCaption
    self.steps = steps
    self.hint = hint
    self.status = status
    self.reopen = reopen
    self.close = close
    self.moveFirst = moveFirst
    self.showsGhost = showsGhost
  }
}
