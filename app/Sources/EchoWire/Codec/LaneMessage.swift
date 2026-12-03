import Foundation

/// Everything one lane carries, as one type: the lane, and how its messages become bytes and back.
public protocol LaneMessage: Sendable, Equatable {
  /// The lane these messages travel on.
  static var lane: Lane { get }

  /// Reads a message of this lane from its kind and body.
  ///
  /// - Parameters:
  ///   - kind: The kind from its header.
  ///   - body: The bytes after its header.
  /// - Returns: The message.
  /// - Throws: ``WireError`` when the kind or the body isn't a message of this lane.
  static func decode(kind: UInt8, body: Data) throws(WireError) -> Self

  /// The message as it goes on its lane: header and body.
  func encoded() -> Data
}
