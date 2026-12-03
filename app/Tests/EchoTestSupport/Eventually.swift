import Testing

/// Waits for `condition` by letting other tasks run, and records an issue instead of hanging when it never holds.
/// It counts turns, not time, so it never depends on the real clock.
///
/// - Parameters:
///   - turns: How many times other tasks may run before giving up.
///   - condition: What to wait for.
///   - sourceLocation: Where the wait is, for the issue.
public func eventually(
  turns: Int = 100_000,
  _ condition: () async -> Bool,
  sourceLocation: SourceLocation = #_sourceLocation
) async {
  for _ in 0..<turns {
    if await condition() {
      return
    }
    await Task.yield()
  }
  Issue.record("the condition never held", sourceLocation: sourceLocation)
}
