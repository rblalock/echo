import Foundation

/// Where what a drag out of the picture fetched goes: each item at the top, once it arrived whole, to the place the
/// drop gave its promise. Made by whoever holds the drag's promises.
public struct DragDelivery: Sendable {
  /// Moves the items that arrived, by where they are in the visit's folder, in the order offered, to where the drop
  /// put them: the name of the folder they went to, or nil when one couldn't go there.
  public var deliver: @Sendable ([URL]) async -> String?
  /// The fetch ended any other way: every promise not yet kept fails.
  public var failed: @Sendable () -> Void

  /// Creates the delivery from its parts.
  ///
  /// - Parameters:
  ///   - deliver: Moves what arrived to where the drop put it.
  ///   - failed: Fails the promises not yet kept.
  public init(deliver: @escaping @Sendable ([URL]) async -> String?, failed: @escaping @Sendable () -> Void) {
    self.deliver = deliver
    self.failed = failed
  }
}
