import AppKit
import SwiftUI

/// Echo's icon on the guide, placed by SwiftUI: an ``AppDragSource``, where the ghost starts.
struct AppDragIcon: NSViewRepresentable {
  /// The app dragged: this copy of Echo.
  let app: URL
  /// The ghost, which starts at the icon and steps aside while the person points at it or drags it.
  let ghost: DragGhost
  /// Told whether a drag of Echo runs, as the card dims meanwhile.
  let dragging: @MainActor (Bool) -> Void
  /// Told when a drag of Echo landed.
  let landed: @MainActor () -> Void

  func makeNSView(context: Context) -> AppDragSource {
    let view = AppDragSource(app: app, label: GuideWords.iconName, help: GuideWords.dragHelp)
    ghost.source = view
    updateNSView(view, context: context)
    return view
  }

  // The guide redraws with its latest closures; the icon itself never changes.
  func updateNSView(_ view: AppDragSource, context: Context) {
    view.busy = { [weak ghost, dragging] pointing, isDragging in
      ghost?.pause(pointing || isDragging)
      dragging(isDragging)
    }
    view.landed = landed
  }
}
