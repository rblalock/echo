import Synchronization

/// Keeps every value a closure is called with, for a test to look at.
public final class Recorder<Value: Sendable>: Sendable {
  private let values = Mutex<[Value]>([])

  /// An empty recorder.
  public init() {}

  /// The last value, if any.
  public var last: Value? {
    values.withLock { $0.last }
  }

  /// Every value, in order.
  public var all: [Value] {
    values.withLock { $0 }
  }

  /// Keeps a value.
  public func record(_ value: Value) {
    values.withLock { $0.append(value) }
  }
}
