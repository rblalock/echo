import Foundation

extension Landing {
  /// Nowhere to land: every offer is refused as the folder can't be used, and nothing is written.
  static var refusing: Landing {
    Landing(
      room: { nil },
      arrival: { nil },
      keep: { $0 },
      spot: { _ in DropSpot() },
      save: { _, _ in nil },
      reveal: { _ in },
      clear: {}
    )
  }
}
