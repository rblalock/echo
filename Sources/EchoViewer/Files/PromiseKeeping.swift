import Foundation

/// The promises of one drag out of the picture, as places ask to have them kept: the first ask starts the fetch; once
/// what came is whole, each promise asked for is kept, and one asked for later is kept as it is asked; once the fetch
/// failed, each fails, now or as it is asked. So every place that asked is answered, and only once.
public struct PromiseKeeping<Handler> {
  /// What becomes of a promise as it is asked for.
  public enum Answer {
    /// It waits for the fetch, which this ask starts when it is the first.
    case wait(starts: Bool)
    /// It is kept now, by moving this item, which came whole, to its place.
    case keep(URL)
    /// It fails now.
    case fail
  }

  /// A promise asked for before what came was whole, as it is kept: the item to move, if one came for it, its place,
  /// and who to tell.
  public struct Keeping {
    /// The item that came for it, nil when none did.
    public let item: URL?
    /// Where the place asked for it.
    public let place: URL
    /// Who to tell how it went.
    public let handler: Handler
  }

  private var asked: [Int: (place: URL, handler: Handler)] = [:]
  private var arrived: [URL]?
  private var failed = false
  private var started = false

  /// None asked for yet.
  public init() {}

  /// A place asked to have a promise kept.
  ///
  /// - Parameters:
  ///   - index: The promise's item, in the drag's order.
  ///   - place: Where the place asked for it.
  ///   - handler: Who to tell how it went, once it is kept or fails.
  /// - Returns: What becomes of it now.
  public mutating func ask(_ index: Int, at place: URL, handler: Handler) -> Answer {
    if let arrived {
      return arrived.indices.contains(index) ? .keep(arrived[index]) : .fail
    }
    guard !failed else {
      return .fail
    }
    asked[index] = (place, handler)
    defer { started = true }
    return .wait(starts: !started)
  }

  /// What came is whole: the promises asked for so far, in the drag's order, each to keep with the item that came for
  /// it.
  ///
  /// - Parameter items: What came, by item, in the drag's order.
  /// - Returns: The promises to keep now.
  public mutating func arrive(_ items: [URL]) -> [Keeping] {
    arrived = items
    defer { asked = [:] }
    return asked.keys
      .sorted()
      .compactMap { index in
        guard let promise = asked[index] else {
          return nil
        }
        let item = items.indices.contains(index) ? items[index] : nil
        return Keeping(item: item, place: promise.place, handler: promise.handler)
      }
  }

  /// The fetch ended without what came: those asked for so far, to fail now; any asked for later fails as it is.
  ///
  /// - Returns: Who to tell.
  public mutating func fail() -> [Handler] {
    failed = true
    defer { asked = [:] }
    return asked.keys
      .sorted()
      .compactMap { asked[$0]?.handler }
  }
}
