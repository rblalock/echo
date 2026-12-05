import AppKit

extension NSMenuItem {
  /// An item answering `chord`, as Echo's menus have it (``MenuKeys``).
  ///
  /// - Parameters:
  ///   - title: Its title.
  ///   - action: What it sends.
  ///   - chord: Its key with its modifiers, if it has one.
  convenience init(title: String, action: Selector?, chord: MenuChord?) {
    self.init(title: title, action: action, keyEquivalent: chord?.character ?? "")
    if let chord {
      keyEquivalentModifierMask = chord.modifiers.eventFlags
    }
  }
}
