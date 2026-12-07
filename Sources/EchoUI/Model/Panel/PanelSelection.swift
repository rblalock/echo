/// What the panel's keyboard lands on: the Macs that can be opened, then Settings… and Quit, wrapping at either end,
/// one row lit at a time as in a menu.
public enum PanelSelection {
  /// The rows the keyboard can land on, in order.
  ///
  /// - Parameter macs: The panel's Macs.
  /// - Returns: The Macs that can be opened, then Settings… and Quit.
  public static func rows(_ macs: [PanelMac]) -> [PanelRow] {
    macs.filter(\.canOpen)
      .map { PanelRow.mac($0.id) } + [.settings, .checkUpdates, .quit]
  }

  /// The row after `current`, `step` rows on.
  ///
  /// - Parameters:
  ///   - current: The lit row, if any.
  ///   - step: 1 down, -1 up.
  ///   - rows: The rows the keyboard can land on.
  /// - Returns: The row to light.
  public static func next(after current: PanelRow?, step: Int, in rows: [PanelRow]) -> PanelRow? {
    guard !rows.isEmpty else {
      return nil
    }
    guard let index = current.flatMap({ rows.firstIndex(of: $0) }) else {
      return step > 0 ? rows.first : rows.last
    }
    return rows[(index + step + rows.count) % rows.count]
  }

  /// What Return does on the lit row: opens its Mac, or Settings, or quits; nothing on a Mac that can't be opened.
  ///
  /// - Parameters:
  ///   - row: The lit row, if any.
  ///   - macs: The panel's Macs.
  /// - Returns: The event, or nil.
  public static func event(for row: PanelRow?, in macs: [PanelMac]) -> PanelEvent? {
    let openable = rows(macs)
    return switch row {
    case .settings:
      .settings
    case .checkUpdates:
      .checkUpdates
    case .quit:
      .quit
    case .mac(let id) where openable.contains(.mac(id)):
      .open(id: id)
    case .mac, nil:
      nil
    }
  }
}
