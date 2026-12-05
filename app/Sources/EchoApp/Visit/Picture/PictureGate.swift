import EchoViewer
import Synchronization

/// A visit's way to the picture's layer, which every visit shares in turn: shut as the visit ends, so a session still
/// winding down never draws there afterwards. Only sending a picture to the screen holds the gate, never waiting for a
/// drawable, so shutting it never stalls on a layer that holds its drawables back; a picture ready after it shut is
/// dropped.
final class PictureGate: Sendable {
  private let open = Mutex(true)

  /// `renderer`, drawing only while the gate is open.
  ///
  /// - Parameter renderer: What draws the pictures.
  /// - Returns: The gated sink.
  func sink(_ renderer: PictureRenderer) -> PictureSink {
    renderer.sink { [self] present in
      self.open.withLock { isOpen in
        if isOpen {
          present()
        }
        return isOpen
      }
    }
  }

  /// Shuts the gate: nothing more reaches the screen through it.
  func shut() {
    open.withLock { $0 = false }
  }
}
