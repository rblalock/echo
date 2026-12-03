import EchoLink
import EchoWire

extension Posting {
  /// Input through `CGEvent` on this Mac, and its clipboard; without an event source, nothing can be posted.
  @MainActor
  static func live() -> Posting {
    let clipboard = Clipboard(skipsCurrent: true)
    let poster = InputPoster(clipboard: clipboard)
    // Unstructured: the poster's queue runs for the session; `finish` ends it after letting go of everything.
    let working = Task { await poster?.work() }
    let (locks, report) = AsyncStream<Bool>.makeStream()
    let watch = LockWatch { locked in
      poster?.lock(locked)
      report.yield(locked)
    }
    return Posting(
      post: { poster?.post($0) },
      show: { poster?.show($0) },
      mayControl: { poster?.mayControl ?? false },
      copied: { await clipboard.copied(asking: false) },
      locks: locks,
      finish: {
        watch.stop()
        report.finish()
        poster?.finish()
        await working.value
      }
    )
  }
}
