import SwiftUI

/// Where each segment of a ``SegmentedCapsule`` sits, by its value, so one highlight can travel between them.
struct SegmentBounds<Value: Hashable>: PreferenceKey {
  // Computed, as an anchor isn't Sendable and a stored static must be.
  static var defaultValue: [Value: Anchor<CGRect>] {
    [:]
  }

  static func reduce(value: inout [Value: Anchor<CGRect>], nextValue: () -> [Value: Anchor<CGRect>]) {
    value.merge(nextValue()) { $1 }
  }
}
