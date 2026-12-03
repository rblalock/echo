/// Whether Echo opens when the person logs in, as macOS records it: a seam, live through `SMAppService` and faked in
/// tests.
struct LoginItem {
  /// Whether it is on, or waiting for the person's approval in System Settings.
  var isOn: () -> Bool
  /// Turns it on or off, and returns whether macOS took the change.
  var set: (_ on: Bool) -> Bool
}
