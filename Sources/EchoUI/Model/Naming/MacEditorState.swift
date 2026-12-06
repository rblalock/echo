/// A Mac's name and icon while they are being changed: the draft, which every place the Mac shows follows live, and
/// the editor's words.
public struct MacEditorState: Equatable, Sendable {
  /// The Mac being changed.
  public var target: EditTarget
  /// Where it is being changed.
  public var place: EditPlace
  /// The name as typed so far; empty for the Mac's own name.
  public var name: String
  /// The Mac's own name, shown in the empty field.
  public var placeholder: String
  /// "Name", which VoiceOver calls the field.
  public var nameLabel: String
  /// Who sees the name: "Only this Mac uses this name." or "Other Macs see this name."
  public var note: String
  /// The icon drawn now: the one picked, else the one its name suggests.
  public var icon: MacIcon
  /// The icons offered.
  public var choices: [MacIconChoice]
  /// "Icon", which VoiceOver calls the icons.
  public var iconsLabel: String
  /// "Reset".
  public var reset: String
  /// Whether anything is chosen to reset.
  public var canReset: Bool
  /// "Cancel".
  public var cancel: String
  /// "Save".
  public var save: String

  /// Creates the state.
  public init(
    target: EditTarget,
    place: EditPlace,
    name: String,
    placeholder: String,
    nameLabel: String,
    note: String,
    icon: MacIcon,
    choices: [MacIconChoice],
    iconsLabel: String,
    reset: String,
    canReset: Bool,
    cancel: String,
    save: String
  ) {
    self.target = target
    self.place = place
    self.name = name
    self.placeholder = placeholder
    self.nameLabel = nameLabel
    self.note = note
    self.icon = icon
    self.choices = choices
    self.iconsLabel = iconsLabel
    self.reset = reset
    self.canReset = canReset
    self.cancel = cancel
    self.save = save
  }

  /// Whether the editor shows at `place` for `target`.
  ///
  /// - Parameters:
  ///   - target: A Mac.
  ///   - place: A place it can be changed.
  /// - Returns: Whether this is the one.
  public func shows(_ target: EditTarget, at place: EditPlace) -> Bool {
    self.target == target && self.place == place
  }
}
