import EchoLink
import EchoWire

/// Pastes still on their way after their ``PasteHold`` ran out, and a ⌘V pressed meanwhile with nothing new copied: it
/// would paste what was on the other Mac's clipboard before, so it waits, and goes once the last of them is there. More
/// presses make one ⌘V. If that paste doesn't land there, control stops or something newer is copied, it never goes.
public struct LatePaste: Equatable, Sendable {
  // Each paste that went late, less each that ended. An end may be heard just before its paste is told it went late,
  // so this can dip below 0 for a moment.
  private var going = 0
  private var key: Key?

  /// None on their way.
  public init() {}

  /// A paste's patience ran out while it was still on its way.
  public mutating func wentLate() {
    going += 1
  }

  /// A ⌘V pressed with nothing new copied: it waits while a paste is on its way, in place of any that waits already.
  ///
  /// - Parameter key: The V key going down, with ⌘.
  /// - Returns: Whether it waits; when not, nothing is on its way and it goes now.
  @discardableResult
  public mutating func press(_ key: Key) -> Bool {
    guard going > 0 else {
      return false
    }
    self.key = key
    return true
  }

  /// Control stopped, or a newer copy goes: the ⌘V waiting never goes.
  public mutating func drop() {
    key = nil
  }

  /// A paste that went late ended.
  ///
  /// - Parameter end: How its transfer ended.
  /// - Returns: The ⌘V to send now: only when it was the last on its way and put what was copied on the clipboard.
  public mutating func ended(_ end: FileEnd) -> Key? {
    going -= 1
    guard going <= 0 else {
      return nil
    }
    defer { key = nil }
    return PasteHold.isOnClipboard(after: end) ? key : nil
  }
}
