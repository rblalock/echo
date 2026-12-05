import SwiftUI

/// The one picture pane, handed to the main window's card, which frames it at the picture's room. The pane draws and
/// routes everything itself; SwiftUI only places it.
struct PictureStage: NSViewRepresentable {
  let pane: PicturePane

  func makeNSView(context: Context) -> PicturePane {
    pane
  }

  func updateNSView(_ nsView: PicturePane, context: Context) {}
}
