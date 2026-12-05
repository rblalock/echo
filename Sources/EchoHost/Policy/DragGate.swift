import EchoWire
import Foundation

/// Whether a drag on this Mac is offered to the viewer as its pointer leaves the picture: only one begun under the
/// viewer's own press, so a drag the person makes at this Mac's mouse is never offered; only files, as a promised file
/// names nothing to fetch; and only while the viewer may control this Mac and the screen isn't locked. Whether each
/// file is there to be sent is told by the walk that will send it.
enum DragGate {
  /// The files a drag offers.
  ///
  /// - Parameters:
  ///   - named: What the drag pasteboard names now.
  ///   - pressed: Its change count at the viewer's press, as ``DragPress`` keeps it; nil when there is none.
  ///   - mayControl: Whether the viewer may control this Mac now: never after the session was ended from here.
  ///   - locked: Whether the screen is locked.
  /// - Returns: The files, 1 to ``DragOffered/mostItems``; nil to say nothing.
  static func offered(_ named: DragLook.Named, pressed: Int?, mayControl: Bool, locked: Bool) -> [URL]? {
    guard OfferGate.offers(mayControl: mayControl, locked: locked), let pressed, named.count != pressed else {
      return nil
    }
    guard named.promises == 0, !named.files.isEmpty, named.files.count <= DragOffered.mostItems else {
      return nil
    }
    return named.files
  }

  /// Whether a drag may yet begin under the press: none has, as the drag pasteboard is as it was at the press, so it is
  /// looked at again a moment later, as the moves that carried the pointer out may still be on their way to the app.
  ///
  /// - Parameters:
  ///   - named: What the drag pasteboard names now.
  ///   - pressed: Its change count at the press.
  /// - Returns: Whether to look again.
  static func mayYetBegin(_ named: DragLook.Named, pressed: Int?) -> Bool {
    named.count == pressed
  }
}
