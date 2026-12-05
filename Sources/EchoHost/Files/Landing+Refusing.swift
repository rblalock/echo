import EchoLink

extension Landing {
  /// Nowhere to land: every offer is refused as the folder can't be used, and nothing is written.
  static var refusing: Landing {
    Landing(
      folder: .refusing,
      spot: { _ in DropSpot() },
      save: { _, _ in nil },
      hold: { _ in nil },
      adopt: { _ in nil }
    )
  }
}
