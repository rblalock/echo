/// This Mac at the sidebar's top: its name and kind, whether it is shared, with the switch, and under it who is using
/// it and any problem with a way forward.
public struct ThisMacState: Equatable, Sendable {
  /// "This Mac".
  public var heading: String
  /// Its name.
  public var name: String
  /// The SF Symbol for its kind.
  public var symbol: String
  /// "Shared", "Not shared", or what it needs, such as "Needs Screen Recording".
  public var line: String
  /// Whether the line says what it needs: drawn in orange, and a click on it opens Sharing in Settings.
  public var needsFix: Bool
  /// Whether this Mac is shared.
  public var isSharing: Bool
  /// What VoiceOver calls the switch: "Share this Mac".
  public var shareLabel: String
  /// The Mac using this one, if any.
  public var person: PanelPerson?
  /// A problem with a way forward, if any.
  public var callout: PanelCallout?
  /// A problem with no button, said in one line, if any.
  public var problemLine: String?

  /// Creates the row.
  public init(
    heading: String,
    name: String,
    symbol: String,
    line: String,
    needsFix: Bool,
    isSharing: Bool,
    shareLabel: String,
    person: PanelPerson?,
    callout: PanelCallout?,
    problemLine: String?
  ) {
    self.heading = heading
    self.name = name
    self.symbol = symbol
    self.line = line
    self.needsFix = needsFix
    self.isSharing = isSharing
    self.shareLabel = shareLabel
    self.person = person
    self.callout = callout
    self.problemLine = problemLine
  }
}
