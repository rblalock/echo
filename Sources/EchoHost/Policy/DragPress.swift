/// The viewer's primary press, as a drag on this Mac may begin under it: noted with the drag pasteboard's change count
/// as the button goes down, and forgotten as it goes up, as everything is let go, or once input stops being taken, so a
/// drag the person then makes at this Mac's own mouse is never taken for one begun under it. It is good for one offer.
struct DragPress {
  // The drag pasteboard's change count at the press, and how many times input had stopped being taken then.
  private var noted: (count: Int, stops: Int)?

  /// The button went down.
  ///
  /// - Parameters:
  ///   - count: The drag pasteboard's change count now.
  ///   - stops: How many times input has stopped being taken.
  mutating func down(count: Int, stops: Int) {
    noted = (count, stops)
  }

  /// The button went up, or everything was let go.
  mutating func up() {
    noted = nil
  }

  /// The count a drag must differ from to have begun under the press, as the press leaves the picture; nil when there
  /// is no press, or input stopped being taken since it was made.
  ///
  /// - Parameter stops: How many times input has stopped being taken.
  /// - Returns: The count at the press.
  func pressed(stops: Int) -> Int? {
    guard let noted, noted.stops == stops else {
      return nil
    }
    return noted.count
  }

  /// A drag was offered under the press: no other is.
  mutating func offered() {
    noted = nil
  }
}
