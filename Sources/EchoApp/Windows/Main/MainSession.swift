import EchoUI
import Foundation

/// What is the main window's own, not the app's: the row chosen, how the sidebar stands, and the window's size, full
/// screen and resizing.
struct MainSession: Equatable {
  /// The row the person chose; nil for the first Mac listed.
  var chosen: Chosen?
  /// How the sidebar stands.
  var sidebar: SidebarFit
  /// The window's content size.
  var size = MainLayout.firstSize
  /// The window's full screen.
  var fullScreen = FullScreenState()
  /// Bumped to play the control hint again while the picture has the screen (``HintMoment``).
  var hintPlays = 0
  /// Whether the window is being resized.
  var isResizing = false
  /// Where the window buttons end, as the window measured them.
  var windowButtons = MainLayout.windowButtons
  /// The Mac picked while the window asks whether to leave the Mac open for it.
  var switching: SwitchAsk?
  /// A Mac's name and icon while the person changes them here.
  var editing: MacEdit?

  /// Whether something is over the picture or the window is moving under it, when nothing goes to the other Mac: the
  /// sidebar shown over the card, the question before switching, or the window on its way into full screen or out of
  /// it.
  ///
  /// - Parameter onStage: Whether a visit's picture has the card.
  /// - Returns: Whether the picture is covered.
  func coversPicture(onStage: Bool) -> Bool {
    sidebar.overlayShown(onStage: onStage) || switching != nil || !fullScreen.hasLanded
  }

  /// Whether what the person does in a visit leaves full screen as well: Disconnect, while the stage takes the
  /// screen, back to the window as it was before the visit. A visit that ends by itself stays in full screen, with its
  /// message, where the person is looking.
  ///
  /// - Parameters:
  ///   - event: What the person did.
  ///   - onStage: Whether a visit's picture has the card.
  /// - Returns: Whether the window leaves full screen.
  func leavesFullScreen(on event: ViewerEvent, onStage: Bool) -> Bool {
    event == .leave && onStage && fullScreen.isFullScreen && fullScreen.hasLanded
  }
}
