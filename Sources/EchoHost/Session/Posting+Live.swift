import EchoLink
import EchoWire
import Foundation

extension Posting {
  /// Input through `CGEvent` on this Mac, and its clipboard; without an event source, nothing can be posted.
  ///
  /// - Parameters:
  ///   - opening: The guard's opening for the drop's own events.
  ///   - hidden: Where the drop's panel is left out of the picture.
  /// - Returns: The posting.
  @MainActor
  static func live(opening: DropOpening, hidden: HiddenWindows) -> Posting {
    let clipboard = Clipboard(skipsCurrent: true)
    let dropper = PostedDrop(opening: opening, hidden: hidden)
    let poster = InputPoster(clipboard: clipboard) { files, point in
      await dropper.drop(files, at: point)
    }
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
      point: { x, y in await poster?.point(x: x, y: y) },
      drop: { files, point in await poster?.drop(files, at: point) ?? false },
      copied: { files in await clipboard.copied(asking: false, files: files) },
      again: { await clipboard.again() },
      copy: { pasted in
        switch pasted {
        case .files(let files): await clipboard.write(files: files)
        case .picture(let picture): await clipboard.write(picture: picture)
        }
      },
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
