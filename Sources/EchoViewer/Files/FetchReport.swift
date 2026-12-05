import EchoLink
import EchoWire

/// Where the files the other Mac offered have got to, for the window: waiting for Bring, coming, or how they came.
public struct FetchReport: Equatable, Sendable {
  /// A fetch's stage.
  public enum Stage: Equatable, Sendable {
    /// Over what comes by itself, waiting for the person to ask.
    case asking
    /// A picture larger than one is held: never fetched.
    case tooBig
    /// Coming: the bytes of files taken so far, of all of them, never fewer than shown before.
    case getting(taken: UInt64, of: UInt64)
    /// The link dropped under it: it waits for the connection, where it stood, to go on once it is back.
    case paused(taken: UInt64, of: UInt64)
    /// A picture came whole, but something was copied here meanwhile, so it was left off the clipboard, as a picture
    /// has nowhere else to go.
    case leftOffClipboard
    /// Over.
    case ended(FileEnd)
  }

  /// The first item's name, as the other Mac offered it.
  public var name: String
  /// Every item offered, at every depth.
  public var items: UInt32
  /// The bytes of every file offered.
  public var bytes: UInt64
  /// Copied files, or a copied picture.
  public var purpose: FilePurpose
  /// Where it has got to.
  public var stage: Stage

  /// The report of an offer, at a stage.
  ///
  /// - Parameters:
  ///   - offered: The offer.
  ///   - stage: Where it has got to.
  public init(_ offered: FilesOffered, stage: Stage) {
    name = offered.name
    items = offered.items
    bytes = offered.bytes
    purpose = offered.purpose
    self.stage = stage
  }

  /// Whether nothing more becomes of it.
  public var isOver: Bool {
    switch stage {
    case .asking, .getting, .paused: false
    case .tooBig, .leftOffClipboard, .ended: true
    }
  }

  /// Whether it is coming, or waits to, and so may be cancelled.
  public var isCancellable: Bool {
    switch stage {
    case .getting, .paused: true
    case .asking, .tooBig, .leftOffClipboard, .ended: false
    }
  }
}
