import EchoLink
import EchoWire

/// A paste of files or a picture holds the ⌘V, and the input behind it, until the other Mac has what was copied on its
/// clipboard: the ⌘V follows only when that came within ``patience``. Later, the input goes on without it, the files
/// still go, and the window says to press ⌘V there.
public struct PasteHold: Equatable, Sendable {
  /// How a hold ended.
  public enum Step: Equatable, Sendable {
    /// What was copied is on the other Mac's clipboard in time: the ⌘V follows, then the input held behind it.
    case paste
    /// It took longer than ``PasteHold/patience``: the input held goes without the ⌘V, and the copy lands when it
    /// lands.
    case late
    /// It didn't land: the input held goes without the ⌘V, and the copy goes again with the next one if
    /// ``PasteHold/goesAgain`` says so.
    case missed
  }

  /// How long a ⌘V waits for what it pastes: a screenshot on a local network is there well within it, and a key held
  /// longer stops feeling like the paste the person pressed. Unmeasured between two Macs; the live check sets it.
  public static let patience = Duration.milliseconds(1500)

  /// How the hold ended; nil while it holds.
  public private(set) var step: Step?

  /// Whether what was copied goes again with the next ⌘V: its transfer ended, in time or late, without putting it on
  /// the other Mac's clipboard, for a reason that may pass. Too big, too many items, no room or unreadable, it would
  /// only fail again, and hold back every ⌘V while it stays copied, so the next ⌘V pastes what is there instead.
  public private(set) var goesAgain = false

  /// A hold from the ⌘V.
  public init() {}

  /// Whether the ⌘V still waits.
  public var isHolding: Bool {
    step == nil
  }

  /// Whether the patience ran out first, so whatever lands is pasted only by a ⌘V pressed there.
  public var isLate: Bool {
    step == .late
  }

  /// The transfer ended: what the hold does now, or nil when it was over already.
  ///
  /// - Parameter end: How it ended.
  /// - Returns: The step, the first time only.
  public mutating func ended(_ end: FileEnd) -> Step? {
    goesAgain = Self.mayLand(after: end)
    guard step == nil else {
      return nil
    }
    step = Self.isOnClipboard(after: end) ? .paste : .missed
    return step
  }

  // Whether a transfer that ended so put what was copied on the other Mac's clipboard.
  static func isOnClipboard(after end: FileEnd) -> Bool {
    if case .landed(let landing) = end { landing.outcome == .onClipboard } else { false }
  }

  /// The patience ran out: what the hold does now, or nil when it was over already.
  ///
  /// - Returns: The step, the first time only.
  public mutating func ranOut() -> Step? {
    guard step == nil else {
      return nil
    }
    step = .late
    return step
  }

  // Whether sending the copy again may put it on the other Mac's clipboard, after a transfer that ended so.
  private static func mayLand(after end: FileEnd) -> Bool {
    switch end {
    case .landed, .refused(.noRoom), .refused(.tooManyItems), .failed(.couldntRead), .failed(.noRoom),
      .failed(.badEntry):
      false
    case .refused, .failed, .cut, .dropped, .notOpened:
      true
    }
  }
}
