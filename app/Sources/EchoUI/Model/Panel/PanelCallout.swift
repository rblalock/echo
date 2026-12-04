/// A problem the panel shows under its switch with a way forward: a short title, one line, and a button or two.
public struct PanelCallout: Equatable, Sendable {
  /// One of its buttons.
  public struct Action: Equatable, Sendable {
    /// "Try Again", "Show Macs".
    public var title: String
    /// What a click sends.
    public var event: PanelEvent
    /// Whether it is the next step, drawn in the accent.
    public var isPrimary: Bool

    /// Creates the button.
    public init(title: String, event: PanelEvent, isPrimary: Bool = false) {
      self.title = title
      self.event = event
      self.isPrimary = isPrimary
    }
  }

  /// "Sharing couldn't start".
  public var title: String
  /// The cause, or what to do.
  public var detail: String
  /// Its buttons, in order.
  public var actions: [Action]

  /// Creates the callout.
  public init(title: String, detail: String, actions: [Action]) {
    self.title = title
    self.detail = detail
    self.actions = actions
  }
}
