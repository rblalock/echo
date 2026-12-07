/// Runs `work`, failing with `failure` if it takes longer than `limit`. Whichever comes second is cancelled and not
/// waited for, so a deadline returns on time even when the work is slow to stop, as a dial to a Mac that never
/// answers is. Cancelled, it fails with ``LinkError/closed``.
func withDeadline<Value: Sendable>(
  _ limit: Duration,
  failure: LinkError,
  pause: @escaping @Sendable (Duration) async throws -> Void,
  _ work: @escaping @Sendable () async throws(LinkError) -> Value
) async throws(LinkError) -> Value {
  try await withDeadline(limit, failure: failure, endingOn: AsyncStream { $0.finish() }, pause: pause, work)
}

/// Runs `work` as ``withDeadline(_:failure:pause:_:)`` does, and fails at once with the first error `early` gives,
/// as a dial fails the moment a Mac presents the wrong key, rather than when its time runs out.
func withDeadline<Value: Sendable>(
  _ limit: Duration,
  failure: LinkError,
  endingOn early: AsyncStream<LinkError>,
  pause: @escaping @Sendable (Duration) async throws -> Void,
  _ work: @escaping @Sendable () async throws(LinkError) -> Value
) async throws(LinkError) -> Value {
  try await withDeadline(limit, failure: failure, cancelled: .closed, endingOn: early, pause: pause, work)
}

/// Runs `work`, failing with `failure` if it takes longer than `limit`, at once with the first error `early` gives,
/// or with `cancelled` when the caller is cancelled. Whichever comes second is cancelled and not waited for, so a
/// deadline returns on time even when the work is slow to stop, or can't.
///
/// - Parameters:
///   - limit: The longest wait.
///   - failure: What a wait that ran out throws.
///   - cancelled: What a cancelled wait throws.
///   - early: Errors that end the wait before its time.
///   - pause: Waits out `limit`.
///   - lost: Given the work's value when it comes after the wait ended, so what it made can be undone.
///   - work: What is waited for.
/// - Returns: The work's value.
/// - Throws: The work's error, `failure`, the first of `early`, or `cancelled`.
public func withDeadline<Value: Sendable, Failure: Error>(
  _ limit: Duration,
  failure: Failure,
  cancelled: Failure,
  endingOn early: AsyncStream<Failure> = AsyncStream { $0.finish() },
  pause: @escaping @Sendable (Duration) async throws -> Void,
  lost: @escaping @Sendable (Value) -> Void = { _ in },
  _ work: @escaping @Sendable () async throws(Failure) -> Value
) async throws(Failure) -> Value {
  let race = Race<Result<Value, Failure>>()
  let outcome = await withTaskCancellationHandler {
    await withCheckedContinuation { (waiting: CheckedContinuation<Result<Value, Failure>, Never>) in
      race.wait(waiting)
      // Unstructured: the work and the timer run on their own, so the first to finish settles the race at once.
      let working = Task {
        do throws(Failure) {
          let value = try await work()
          if !race.settle(.success(value)) {
            lost(value)
          }
        } catch {
          race.settle(.failure(error))
        }
      }
      // Unstructured: the timer, as above.
      let timing = Task {
        if (try? await pause(limit)) != nil {
          race.settle(.failure(failure))
        }
      }
      // Unstructured: the early ending, as above.
      let ending = Task {
        for await error in early {
          race.settle(.failure(error))
          return
        }
      }
      race.onSettle {
        working.cancel()
        timing.cancel()
        ending.cancel()
      }
    }
  } onCancel: {
    race.settle(.failure(cancelled))
  }
  return try outcome.get()
}
