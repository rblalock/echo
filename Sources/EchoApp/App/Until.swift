import Observation

/// Returns once `condition` holds, reading it again only when something it read changes, or once the caller is
/// cancelled: how an app's work waits on its observable state.
///
/// - Parameter condition: Reads the observable state.
func until(_ condition: @escaping () -> Bool) async {
  while !Task.isCancelled {
    let (changes, changed) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    guard !withObservationTracking(condition, onChange: { changed.yield() }) else {
      return
    }
    for await _ in changes {
      break
    }
  }
}
