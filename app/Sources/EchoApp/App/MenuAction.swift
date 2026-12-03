import AppKit

/// A closure a menu item runs, and what the item shows each time its menu opens. The item keeps it as its
/// represented object, since a target is held weakly.
final class MenuAction: NSObject, NSMenuItemValidation {
  /// What an item shows when its menu opens.
  struct Look {
    var enabled = true
    var on = false
    var title: String?
  }

  private let run: () -> Void
  private let look: () -> Look

  private init(_ run: @escaping () -> Void, look: @escaping () -> Look) {
    self.run = run
    self.look = look
  }

  /// A menu item that runs `action`.
  ///
  /// - Parameters:
  ///   - title: Its title.
  ///   - key: Its key equivalent.
  ///   - modifiers: The key's modifiers.
  ///   - look: Whether it applies now, whether it shows a checkmark, and its title now, if that changes.
  ///   - action: What it does.
  /// - Returns: The item.
  static func item(
    _ title: String,
    key: String,
    modifiers: NSEvent.ModifierFlags = .command,
    look: @escaping () -> Look = { Look() },
    action: @escaping () -> Void
  ) -> NSMenuItem {
    let handler = MenuAction(action, look: look)
    let item = NSMenuItem(title: title, action: #selector(fire), keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
    item.target = handler
    item.representedObject = handler
    return item
  }

  @objc private func fire() {
    run()
  }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    let now = look()
    item.state = now.on ? .on : .off
    if let title = now.title {
      item.title = title
    }
    return now.enabled
  }
}
