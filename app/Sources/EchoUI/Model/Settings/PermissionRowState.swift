/// A permission as Setup and Settings show it: what it is for, and where it stands.
public struct PermissionRowState: Equatable, Sendable, Identifiable {
  /// Where it stands, with the words of its control.
  public enum Status: Equatable, Sendable {
    /// Allowed: "On".
    case on(String)
    /// Never asked: "Allow…" asks.
    case allow(String)
    /// Asked and still off: "Open Settings" opens Privacy & Security.
    case openSettings(String)
    /// Asked, and maybe turned on already, which this run can't see: "Reopen", and "Open Settings".
    case reopen(String, settings: String)
    /// Echo is reopening: no button, so it can't be asked twice.
    case reopening(String)
  }

  /// Its identity in lists.
  public var id: String
  /// Its symbol.
  public var symbol: String
  /// Its title.
  public var title: String
  /// What it is for, or where it stands.
  public var detail: String
  /// Where it stands.
  public var status: Status

  /// Creates the row.
  public init(id: String, symbol: String, title: String, detail: String, status: Status) {
    self.id = id
    self.symbol = symbol
    self.title = title
    self.detail = detail
    self.status = status
  }

  /// Whether it is allowed.
  public var isOn: Bool {
    if case .on = status {
      return true
    }
    return false
  }
}
