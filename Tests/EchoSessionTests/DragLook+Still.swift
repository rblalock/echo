@testable import EchoHost

extension DragLook {
  /// A drag pasteboard nothing is dragged on.
  static let still = DragLook(
    count: { 0 },
    named: { DragLook.Named(count: 0, files: [], promises: 0) }
  )
}
