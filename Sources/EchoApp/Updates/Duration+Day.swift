extension Duration {
  /// A day: how often Echo checks for updates by itself, and how long a staged copy waits before it is a leftover.
  nonisolated static let day = Duration.seconds(86_400)
}
