import Observation

/// Open at Login as the switches show it, read from macOS when a window opens and after each change.
@Observable
final class LoginItemState {
  private(set) var isOn: Bool
  /// Whether the last change didn't take, as when Echo runs from outside Applications: only while the switch is not
  /// where the person put it.
  private(set) var failed = false
  // What the person last asked for.
  private var wanted: Bool?
  @ObservationIgnored private let item: LoginItem

  /// Reads it once.
  ///
  /// - Parameter item: Where macOS records it.
  init(_ item: LoginItem) {
    self.item = item
    isOn = item.isOn()
  }

  /// Reads it again, as the person may have changed it in System Settings; a failure is over once it matches.
  func refresh() {
    isOn = item.isOn()
    if isOn == wanted {
      failed = false
    }
  }

  /// Turns it on or off.
  func set(_ on: Bool) {
    wanted = on
    let took = item.set(on)
    refresh()
    failed = !took && isOn != on
  }
}
