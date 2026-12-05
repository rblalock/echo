import EchoWire

/// Whether files copied on this Mac are offered to the viewer, and fetched by it: only while it may control this Mac,
/// as copied text goes, not while the screen is locked, and a fetch only of the offer standing now.
enum OfferGate {
  /// Whether a copy is offered now.
  ///
  /// - Parameters:
  ///   - mayControl: Whether the viewer may control this Mac now: never after the session was ended from here.
  ///   - locked: Whether the screen is locked.
  /// - Returns: Whether it is offered.
  static func offers(mayControl: Bool, locked: Bool) -> Bool {
    mayControl && !locked
  }

  /// Why a fetch is refused, or nil to send what it names.
  ///
  /// - Parameters:
  ///   - fetch: The fetch.
  ///   - standing: The number of the offer standing now, if one is: none once it was fetched.
  ///   - mayControl: Whether the viewer may control this Mac now: never after the session was ended from here.
  ///   - locked: Whether the screen is locked.
  /// - Returns: The refusal, or nil.
  static func refusal(for fetch: FileFetch, standing: UInt32?, mayControl: Bool, locked: Bool) -> FileRefusal? {
    refusal(mayControl: mayControl, locked: locked) ?? (fetch.id == standing ? nil : .gone)
  }

  /// Why what was offered isn't sent now, as to a fetch the link cut and the viewer takes up, or nil to send it.
  ///
  /// - Parameters:
  ///   - mayControl: Whether the viewer may control this Mac now: never after the session was ended from here.
  ///   - locked: Whether the screen is locked.
  /// - Returns: The refusal, or nil.
  static func refusal(mayControl: Bool, locked: Bool) -> FileRefusal? {
    if locked {
      return .locked
    }
    return mayControl ? nil : .notAllowed
  }
}
