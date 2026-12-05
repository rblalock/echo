import EchoWire

/// One transfer's credit: the bytes of entries and data the sender has sent and the receiver hasn't yet said it wrote.
/// Both Macs keep one: the sender to know what it may send, the receiver to give credit back as it writes and to catch
/// a sender that went past it. Pacing alone can't bound what sits unread: a sender keeps sending into a receiver that
/// has stopped (a prompt on its screen, a slow disk), the stack takes every send at once, and past about 1 MiB unread
/// on a 2.4 GHz Wi-Fi every lane of the connection stopped.
public struct SideCredit: Sendable, Equatable {
  /// What the receiver writes before it gives credit back: a credit message per piece would be one per 5 ms. What it
  /// holds back is under this, so a piece of the largest size always fits beside it in the window.
  public static let topUp = 64 * 1024

  /// The bytes sent and not yet given back.
  public private(set) var unread = 0
  // What the receiver wrote since it last gave credit back.
  private var written = 0

  /// A transfer just accepted: the whole window is free.
  public init() {}

  /// The bytes a message costs: entries, data, blocks and packed slices, header included, as they are on the wire;
  /// nothing for the rest, which are few and small and must always go, as a failure must. What a block holds was never
  /// on the wire, and is never counted.
  ///
  /// - Parameter message: The message.
  /// - Returns: Its cost.
  public static func cost(of message: FileMessage) -> Int {
    switch message {
    // Counted, not encoded again: a piece is up to 64 KiB, and both Macs count every one.
    case .data(let data):
      Framing.headerSize + data.bytes.count
    case .packed(let packed):
      Framing.headerSize + packed.bytes.count
    case .entry, .block:
      message.encoded().count
    case .offer, .fetch, .accept, .refuse, .done, .landed, .failed, .credit, .resume, .held, .from:
      0
    }
  }

  /// Whether the sender may send a message of this cost now.
  ///
  /// - Parameters:
  ///   - cost: Its cost.
  ///   - limit: The most the sender lets sit unread now, which the window bounds.
  /// - Returns: Whether it stays within both.
  public func allows(_ cost: Int, within limit: Int = FileCredit.window) -> Bool {
    unread + cost <= min(limit, FileCredit.window)
  }

  /// A message was sent, or, on the receiver, arrived.
  ///
  /// - Parameter cost: Its cost.
  /// - Returns: Whether it stayed within the window; a receiver fails a transfer whose sender went past it.
  public mutating func add(_ cost: Int) -> Bool {
    unread += cost
    return unread <= FileCredit.window
  }

  /// The sender was given credit back.
  ///
  /// - Parameter credit: The credit.
  /// - Returns: Whether it was for bytes that were sent; a sender fails a transfer whose receiver gave back more.
  public mutating func given(_ credit: FileCredit) -> Bool {
    guard Int(credit.bytes) <= unread else {
      return false
    }
    unread -= Int(credit.bytes)
    return true
  }

  /// The receiver wrote what it read.
  ///
  /// - Parameter bytes: The cost of the messages it is done with.
  /// - Returns: The credit to send now, once it has written ``topUp`` since the last.
  public mutating func wrote(_ bytes: Int) -> FileCredit? {
    written += bytes
    guard written >= Self.topUp, let credit = FileCredit(bytes: min(written, unread)) else {
      return nil
    }
    unread -= Int(credit.bytes)
    written -= Int(credit.bytes)
    return credit
  }
}
