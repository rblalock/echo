/// A row with a switch.
public struct SwitchRowState: Equatable, Sendable {
  /// Its title.
  public var title: String
  /// What it is for, or where it stands.
  public var detail: String?
  /// Whether it is on.
  public var isOn: Bool

  /// Creates the row.
  public init(title: String, detail: String?, isOn: Bool) {
    self.title = title
    self.detail = detail
    self.isOn = isOn
  }
}
