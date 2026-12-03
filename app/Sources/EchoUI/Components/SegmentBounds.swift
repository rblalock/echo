import SwiftUI

/// Where each segment of a ``SegmentedCapsule`` sits, by its value, so one highlight can travel between them.
struct SegmentBounds: PreferenceKey {
  // Computed, as an anchor isn't Sendable and a stored static must be.
  static var defaultValue: [AnyHashable: Anchor<CGRect>] {
    [:]
  }

  static func reduce(value: inout [AnyHashable: Anchor<CGRect>], nextValue: () -> [AnyHashable: Anchor<CGRect>]) {
    value.merge(nextValue()) { $1 }
  }
}
