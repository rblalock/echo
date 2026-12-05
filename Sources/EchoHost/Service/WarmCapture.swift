import EchoLink

/// A picture left running as its session ended without a goodbye, kept a moment for the same viewer's next session:
/// it takes the running stream rather than starting a capture and an encoder of its own. One at a time; anything kept
/// that doesn't fit a session starting, or that its time runs out on, stops.
struct WarmCapture {
  // Not measured: long enough for a viewer whose link dropped to come back on its first try, at once or two seconds
  // on, and for a standby that took over to get in; short enough that a viewer gone away isn't captured for long.
  static let keptFor = Duration.seconds(3)

  private var left: (key: KeyHash, showingPointer: Bool, picture: Kept, timer: Task<Void, Never>)?

  /// Keeps a picture for its viewer, with the timer that stops it once its time runs out.
  ///
  /// - Parameters:
  ///   - picture: The picture.
  ///   - key: Its viewer.
  ///   - showingPointer: Whether it shows the pointer.
  ///   - timer: Runs out after ``keptFor``; cancelled once the picture is taken or stops.
  /// - Returns: The picture it took the place of, to be stopped.
  mutating func keep(_ picture: Kept, for key: KeyHash, showingPointer: Bool, timer: Task<Void, Never>) -> Kept? {
    defer { left = (key, showingPointer, picture, timer) }
    return clear()
  }

  /// The picture for a session starting: the one kept, if it is its viewer's with the pointer as it shows it. What
  /// doesn't fit is given back to be stopped.
  ///
  /// - Parameters:
  ///   - key: The session's viewer.
  ///   - showingPointer: Whether its picture shows the pointer.
  /// - Returns: The picture taken, and one that didn't fit.
  mutating func take(for key: KeyHash, showingPointer: Bool) -> (taken: Kept?, unfit: Kept?) {
    guard let left else {
      return (nil, nil)
    }
    let fits = HandoverRule.takes((left.key, left.showingPointer), for: key, showingPointer: showingPointer)
    let picture = clear()
    return fits ? (picture, nil) : (nil, picture)
  }

  /// The picture kept for a viewer, which goes as the person here stops or forgets that viewer.
  ///
  /// - Parameter key: The viewer.
  /// - Returns: Its picture, to be stopped, if one is kept.
  mutating func clear(for key: KeyHash) -> Kept? {
    left?.key == key ? clear() : nil
  }

  /// Everything kept goes, as sharing stops or its time runs out.
  ///
  /// - Returns: The picture kept, to be stopped.
  mutating func clear() -> Kept? {
    defer { left = nil }
    left?.timer.cancel()
    return left?.picture
  }
}
