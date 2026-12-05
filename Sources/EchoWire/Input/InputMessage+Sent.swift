extension InputMessage {
  /// When the viewer sent a key, pointer move, click or scroll; nil for the messages that carry no such time.
  public var sent: UInt64? {
    switch self {
    case .key(let key): key.sent
    case .pointer(let pointer): pointer.sent
    case .click(let click): click.sent
    case .scroll(let scroll): scroll.sent
    case .frameAck, .letGo, .draggedOut, .clipboard: nil
    }
  }

  /// The message with its send time set, for the kinds that carry one; the others come back unchanged.
  ///
  /// - Parameter now: Nanoseconds of the viewer's host time.
  /// - Returns: The stamped message.
  public func stamped(_ now: UInt64) -> InputMessage {
    switch self {
    case .key(var key):
      key.sent = now
      return .key(key)
    case .pointer(var pointer):
      pointer.sent = now
      return .pointer(pointer)
    case .click(var click):
      click.sent = now
      return .click(click)
    case .scroll(var scroll):
      scroll.sent = now
      return .scroll(scroll)
    case .frameAck, .letGo, .draggedOut, .clipboard:
      return self
    }
  }

  /// Whether it lets go of a key or a button, or ends a scroll gesture or its coasting: what a shared Mac posts even
  /// when it comes late, so nothing stays down or mid-gesture.
  public var releases: Bool {
    switch self {
    case .key(let key): !key.down
    case .click(let click): !click.down
    case .scroll(let scroll):
      scroll.phase == .ended || scroll.phase == .cancelled || scroll.momentum == .ended
    case .frameAck, .pointer, .letGo, .draggedOut, .clipboard: false
    }
  }
}
