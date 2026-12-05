import EchoLink

extension FileArrival: Equatable {
  /// How two receives ended, as tests compare them. A cut carries the store it writes to, which has no equality: two
  /// cuts are alike here when they stand at the same place in the same offer, having written as much.
  public static func == (lhs: FileArrival, rhs: FileArrival) -> Bool {
    switch (lhs, rhs) {
    case (.arrived(let left), .arrived(let right)): left == right
    case (.failed(let left), .failed(let right)): left == right
    case (.refused(let left), .refused(let right)): left == right
    case (.cut(let left), .cut(let right)):
      left.offer == right.offer && left.held == right.held && left.written == right.written
    case (.arrived, _), (.failed, _), (.refused, _), (.cut, _): false
    }
  }
}
