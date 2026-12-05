import EchoUI
import Foundation

/// How the main window's sidebar stands: whether the person hid it, whether the window has room for it beside the
/// card, and whether the person asked for it over the card. While a visit's picture has the card the sidebar is away,
/// and the toggle shows it over the picture, so the picture never changes size. Pure, so the toggle's cases are
/// decided in one place.
struct SidebarFit: Equatable {
  /// Whether the person hid the sidebar, which is remembered.
  var hidden: Bool
  /// Whether the window is wide enough for the sidebar beside the card.
  var hasRoom = true
  /// Whether the person asked for the sidebar over the card.
  var overlay = false

  /// How the sidebar stands beside the card: shown only with room for it, not hidden by the person, and no picture on
  /// the card.
  ///
  /// - Parameter onStage: Whether a visit's picture has the card.
  /// - Returns: The mode.
  func mode(onStage: Bool) -> SidebarMode {
    hasRoom && !hidden && !onStage ? .shown : .hidden
  }

  /// Whether the sidebar shows over the card: as asked, while it can't stand beside it for want of room or for a
  /// picture.
  ///
  /// - Parameter onStage: Whether a visit's picture has the card.
  /// - Returns: Whether it shows over the card.
  func overlayShown(onStage: Bool) -> Bool {
    overlay && (onStage || !hasRoom)
  }

  /// The fit for a window `width` wide: its room, crossing the threshold only past its margin.
  ///
  /// - Parameters:
  ///   - width: The window's width.
  ///   - onStage: Whether a visit's picture has the card.
  /// - Returns: The fit.
  func refitted(width: CGFloat, onStage: Bool) -> SidebarFit {
    var fit = self
    fit.hasRoom = MainLayout.wholeSidebar.isAbove(width, wasAbove: hasRoom)
    fit.overlay = fit.overlayShown(onStage: onStage)
    return fit
  }

  /// The toggle: puts away the sidebar shown over the card; shows it there while it can't stand beside the card,
  /// leaving the person's choice as it was; else hides it, or shows it again.
  ///
  /// - Parameter onStage: Whether a visit's picture has the card.
  /// - Returns: The fit.
  func toggled(onStage: Bool) -> SidebarFit {
    var fit = self
    if overlayShown(onStage: onStage) {
      fit.overlay = false
    } else if !hasRoom || onStage {
      fit.overlay = true
    } else {
      fit.overlay = false
      fit.hidden.toggle()
    }
    return fit
  }

  /// The sidebar shown over the card put away, as by a click on the card, Esc or a choice in it.
  ///
  /// - Returns: The fit.
  func dismissed() -> SidebarFit {
    var fit = self
    fit.overlay = false
    return fit
  }
}
