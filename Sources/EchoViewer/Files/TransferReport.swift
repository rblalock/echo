import EchoLink
import EchoWire

/// Where the transfer under way has got to, for the window.
public struct TransferReport: Equatable, Sendable {
  /// A transfer's stage.
  public enum Stage: Equatable, Sendable {
    /// Looking at what was dropped, before anything is sent.
    case reading
    /// Sending: the bytes of files handed to the link, of all of them, never fewer than shown before.
    case sending(sent: UInt64, of: UInt64)
    /// The link dropped under it: it waits for the connection, where it stood, to go on once it is back.
    case paused(sent: UInt64, of: UInt64)
    /// Over.
    case ended(FileEnd)
  }

  /// The first item's name, as it goes.
  public var name: String
  /// How many items were dropped together, a folder counting as one.
  public var count: Int
  /// Where it has got to.
  public var stage: Stage
  /// The bytes of every file, once they were looked at.
  public var bytes: UInt64 = 0
  /// How many drops wait their turn behind it.
  public var waiting: Int
  /// Links left out of the folders sent, as what they point at didn't go.
  public var linksLeftOut: Int
  /// Items dropped with the files that never reached this Mac, so weren't sent.
  public var missed: Int
  /// Why the files go: dropped, or pasted.
  public var purpose: FilePurpose
  /// For a paste, how its ⌘V waits for it; nil for a drop.
  public var hold: PasteHold?

  /// Creates a report.
  public init(
    name: String,
    count: Int,
    stage: Stage,
    waiting: Int = 0,
    linksLeftOut: Int = 0,
    missed: Int = 0,
    purpose: FilePurpose = .dropped,
    hold: PasteHold? = nil
  ) {
    self.name = name
    self.count = count
    self.stage = stage
    self.waiting = waiting
    self.linksLeftOut = linksLeftOut
    self.missed = missed
    self.purpose = purpose
    self.hold = hold
  }

  /// Whether cancelling still changes anything: once every byte is handed over, the other Mac is placing them.
  public var isCancellable: Bool {
    switch stage {
    case .reading: true
    case .sending(let sent, let total), .paused(let sent, let total): sent < total
    case .ended: false
    }
  }
}
