import EchoWire

/// What the viewer holds down on this Mac right now: so letting go releases exactly that, a key held repeats, and a
/// click or scroll carries the modifiers held with it.
struct InputState: Equatable {
  private(set) var keys: Set<UInt16> = []
  private(set) var buttons: Set<UInt8> = []
  private(set) var modifiers: Modifiers = []

  /// Notes a key or a button going down or up.
  ///
  /// - Parameter message: An input message.
  /// - Returns: Whether it is a key going down that was already down: a repeat.
  @discardableResult
  mutating func note(_ message: InputMessage) -> Bool {
    switch message {
    case .key(let key):
      modifiers = key.modifiers
      guard key.down else {
        keys.remove(key.code)
        return false
      }
      return !keys.insert(key.code).inserted
    case .click(let click):
      if click.down {
        buttons.insert(click.button)
      } else {
        buttons.remove(click.button)
      }
      return false
    case .frameAck, .pointer, .scroll, .letGo, .draggedOut, .clipboard:
      return false
    }
  }

  /// The keys and buttons still down, to let go of: keys first, so no modifier stays down behind a button.
  var held: (keys: [UInt16], buttons: [UInt8]) {
    (keys.sorted(), buttons.sorted())
  }
}
