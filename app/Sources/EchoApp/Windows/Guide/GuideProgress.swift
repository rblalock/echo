/// How far the person is with one permission in the guide, from what Echo can see: a drag of Echo that System
/// Settings took, macOS saying the list changed while Echo stays off, and the permission on.
struct GuideProgress: Equatable {
  /// The permission guided.
  var permission: Permission
  /// Whether a drag of Echo landed in System Settings.
  var dropped = false
  /// Whether Echo looks listed but still off: an entry that no longer counts.
  var stale = false
  /// Whether the permission is on.
  var done = false

  /// The permission to guide next: the first still off, in the guide's order, among those this place needs, never
  /// the one just guided.
  ///
  /// - Parameters:
  ///   - current: The permission just guided; nil at the start.
  ///   - needed: The permissions this place needs.
  ///   - states: Where each stands.
  /// - Returns: The next one; nil when nothing is left.
  static func next(after current: Permission?, needed: Set<Permission>, states: [Permission: Bool]) -> Permission? {
    Permission.guideOrder.first { $0 != current && needed.contains($0) && states[$0] != true }
  }

  /// System Settings took a drag of Echo: the drag step is done, and an old entry, if there was one, is taken as
  /// removed, as the steps asked.
  mutating func dropLanded() {
    dropped = true
    stale = false
  }

  /// What Echo reads now: on is done. A notice of macOS's that Accessibility's list changed, settled with nothing
  /// changed, means an entry that no longer counts while Accessibility is guided and still off; it says nothing of
  /// Screen Recording, nor of a permission already on.
  ///
  /// - Parameters:
  ///   - on: Whether Echo reads as on.
  ///   - quietNotice: Whether such a notice came since the last read.
  mutating func read(on: Bool, quietNotice: Bool) {
    guard !done else {
      return
    }
    if on {
      done = true
    } else if quietNotice, permission == .accessibility {
      stale = true
      dropped = false
    }
  }

  /// The guide picked up after Echo reopened: on is done. Screen Recording still off after a drag landed means an old
  /// entry, as reopening is what makes it count; Accessibility, which Echo sees without reopening, goes on where it
  /// was. With no drag, it starts over.
  ///
  /// - Parameters:
  ///   - mark: Where the guide was.
  ///   - on: Whether the permission reads as on now.
  /// - Returns: Where it stands.
  static func resumed(_ mark: GuideMark, on: Bool) -> GuideProgress {
    let reopens = mark.permission == .screenRecording
    return GuideProgress(
      permission: mark.permission,
      dropped: !on && !reopens && mark.dropped,
      stale: !on && reopens && mark.dropped,
      done: on
    )
  }
}
