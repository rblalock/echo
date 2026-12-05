import EchoViewer
import Synchronization

/// A way to the picture's layer, which every visit and every session in it uses in turn: the visit's shuts as the visit
/// ends, and each session's, within the visit's, as that session ends, so a session winding down, or one a standby
/// took over from, never draws there afterwards. Only sending a picture to the screen holds a gate, never waiting for a
/// drawable, so shutting one never stalls on a layer that holds its drawables back; a picture ready after it shut is
/// dropped.
final class PictureGate: Sendable {
  private let open = Mutex(true)
  private let outer: PictureGate?

  /// A gate, open until shut, and only while `outer` is open too when there is one.
  ///
  /// - Parameter outer: The gate this one opens within, as a session's within its visit's.
  init(within outer: PictureGate? = nil) {
    self.outer = outer
  }

  /// `renderer`, drawing only while the gate is open.
  ///
  /// - Parameter renderer: What draws the pictures.
  /// - Returns: The gated sink.
  func sink(_ renderer: PictureRenderer) -> PictureSink {
    renderer.sink { [self] present in passes(present) }
  }

  /// Sends a picture to the screen if the gate, and every gate it opens within, is open.
  ///
  /// - Parameter present: The step that sends it.
  /// - Returns: Whether it went.
  nonisolated func passes(_ present: () -> Void) -> Bool {
    open.withLock { isOpen in
      guard isOpen else {
        return false
      }
      guard let outer else {
        present()
        return true
      }
      return outer.passes(present)
    }
  }

  /// Shuts the gate: nothing more reaches the screen through it.
  func shut() {
    open.withLock { $0 = false }
  }
}
